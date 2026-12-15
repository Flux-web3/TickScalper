"""Amendment A4: controlled-session study on fresh data (see PREREGISTRATION.md A4).

Usage:
  python -m hft_study.run_sessions <raw_dir> <out_dir> dev    # DEV only: selection + DEV report
  python -m hft_study.run_sessions <raw_dir> <out_dir> full   # frozen procedure, VAL/TEST opened once

Phase 1 (both stages) loads DEV days only and evaluates every grid configuration
on DEV / PRIMARY / BASELINE, pooled over the five sessions; one configuration per
strategy x symbol is selected (A4.6 step 1). Phase 2 (`full` only) loads all
splits and runs the selected configurations (and, for STR16_MA, the sibling
M1/M5 configuration, A4.10) under BASELINE, STRESS and FAVOURABLE, then applies
the VAL gate and the TEST criteria exactly once.

Data layout: <raw_dir>/<SYMBOL>/YYYYMMDD_HH.bi5 (UTC hour files). Each maximal run
of consecutive downloaded hours is one data *segment*; Ticks.day holds
FXDAY*10 + segment number, so features, pending orders and open positions never
span a gap. The FX day (17:00 New York roll) is day // 10.
"""
from __future__ import annotations

import datetime as dt
import json
import multiprocessing as mp
import sys
import time
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import numpy as np

from . import catalog as C
from . import sessions as SS
from . import strategies as S
from .data import TRADE_TICK, Ticks, decode_bi5
from .run_study import TICKMILL_SPREAD_SCALE, _prior_move
from .sim import Execution, Trades, run

SYMBOLS = ("EURUSD", "XAUUSD")
SPREAD_CAP = {"EURUSD": 12.0, "XAUUSD": 60.0}
STRESS_SLIP = {"EURUSD": 1.0, "XAUUSD": 5.0}
SCENARIOS = {
    # name: (spread multiplier on Tickmill-scaled spread, or None = Dukascopy raw; Execution factory)
    "BASELINE": (1.0, lambda sym: Execution(latency_ms=150, extra_slip_ticks=0.0, commission_ticks=6.0, cooldown_ms=750)),
    "STRESS": (None, lambda sym: Execution(latency_ms=400, extra_slip_ticks=STRESS_SLIP[sym], commission_ticks=6.0,
                                           cooldown_ms=750)),
    "FAVOURABLE": (0.75, lambda sym: Execution(latency_ms=50, extra_slip_ticks=0.0, commission_ticks=6.0, cooldown_ms=750)),
}
FAMILIES = ("S1_EXISTING", "S2_EXISTING", "STR03_BRK", "STR04_NORM", "STR05_SNAP", "STR16_ENV", "STR16_MA",
            "STR06_IMB")
EXPERIMENTAL = {"STR06_IMB", "STR13_TOD"}
MIN_DEV_TRADES = 150
MIN_VAL_TRADES = 50
MIN_TEST_TRADES, MIN_TEST_DAYS = 100, 10
MIN_TF_TRADES = 30
ALPHA_ONE_SIDED = 0.025          # 95% two-sided CI lower bound > 0
BOOT = 10_000
SUB_MS = 30 * 60_000
PRIMARY_WD = (1, 2, 3)

_TK: dict = {}       # (symbol, scenario) -> Ticks
_ALLOWED: dict = {}  # symbol -> bool mask (quotes inside an admissible window)


# ------------------------------------------------------------------ data
def grid():
    g = {"S1_EXISTING": [{}], "S2_EXISTING": [{}]}
    g.update({k: v for k, v in C.GRID.items() if k in FAMILIES})
    return g



# A4.10b clock labels: a sub-window "+030-060min" is reported as local and UTC
# clock times. UTC shifts with DST, so both regimes are shown (reference
# Wednesdays: 14 Jan 2026 = winter, 15 Jul 2026 = summer in London/NY/Tokyo).
_REF_DAYS = {"winter": dt.date(2026, 1, 14), "summer": dt.date(2026, 7, 15)}
_LOCAL_TZ = {"TOKYO": "TOKYO", "LDN_OPEN": "LONDON", "LDN_NY_OVERLAP": "NEW_YORK",
             "NY_OPEN": "NEW_YORK", "NY_LATE": "NEW_YORK",
             "LONDON": "LONDON", "OVERLAP": "LONDON", "NEW_YORK": "NEW_YORK"}


def subwindow_clock(session: str, b0: int, b1: int | None = None) -> dict:
    """Clock times of 30-min buckets b0..b1 (inclusive) of `session`."""
    b1 = b0 if b1 is None else b1
    out = {}
    for regime, day in _REF_DAYS.items():
        w = next(x for x in SS.windows_for(day) if x.session == session)
        a = w.start_utc + dt.timedelta(minutes=30 * b0)
        e = min(w.start_utc + dt.timedelta(minutes=30 * (b1 + 1)), w.end_utc)
        tz = getattr(SS, _LOCAL_TZ[session])
        if regime == "winter":
            out["local"] = f"{a.astimezone(tz):%H:%M}-{e.astimezone(tz):%H:%M} {_LOCAL_TZ[session].title()}"
        out[f"utc_{regime}"] = f"{a.astimezone(dt.timezone.utc):%H:%M}-{e.astimezone(dt.timezone.utc):%H:%M} UTC"
    return out


def merge_consistent_ranges(entries: list[dict]) -> list[dict]:
    """Join adjacent consistent 30-min buckets of the same strategy/config/session
    into ranges (e.g. 08:00-09:30 London). Descriptive only; each bucket was
    tested on its own, so a merged range carries the weakest member's figures."""
    groups: dict = {}
    for e in entries:
        if e["subwindow"] == "whole" or not e["consistent"]:
            continue
        k = (e["symbol"], e["family"], e["config"], e["session"])
        groups.setdefault(k, []).append(e)
    out = []
    for (sym, fam, cfg, sess), es in groups.items():
        es.sort(key=lambda e: e["bucket"])
        run_ = [es[0]]
        for e in es[1:] + [None]:
            if e is not None and e["bucket"] == run_[-1]["bucket"] + 1:
                run_.append(e); continue
            b0, b1 = run_[0]["bucket"], run_[-1]["bucket"]
            out.append({"symbol": sym, "family": fam, "config": cfg, "session": sess,
                        "buckets": [b0, b1], "clock": subwindow_clock(sess, b0, b1),
                        "min_week_positive_share": min(x["min_week_positive_share"] for x in run_),
                        "min_split_net_mean_ticks": min(x["splits"][s]["net_mean_ticks"]
                                                        for x in run_ for s in SS.SPLITS)})
            run_ = [e] if e is not None else []
    out.sort(key=lambda r: (r["min_week_positive_share"], r["min_split_net_mean_ticks"]), reverse=True)
    return out


def split_of(day: dt.date) -> str | None:
    for k, v in SS.SPLITS.items():
        if day in v:
            return k
    return None


@dataclass
class WindowTable:
    """All admissible (non-excluded) windows: parallel arrays in epoch ms."""
    session: np.ndarray   # int index into SS.SESSIONS
    start: np.ndarray
    end: np.ndarray
    fxday: np.ndarray     # yyyymmdd int
    excluded: list        # (date, session, reason) for the report


def _ms(x: dt.datetime) -> int:
    return int(x.timestamp() * 1000)


def load_raw(raw_dir: Path, symbol: str, days: list[dt.date]):
    """Returns (t, bid, ask, daykey) and the set of present hour starts (ms)."""
    ts, bs, as_, ks = [], [], [], []
    present = set()
    for d in days:
        if d in SS.MARKET_HOLIDAYS:
            continue
        hours = SS.download_hours_utc(d)
        seg, prev = 0, None   # prev = last present hour of this day
        for h in hours:
            f = raw_dir / symbol / f"{h:%Y%m%d_%H}.bi5"
            if not f.exists():
                continue
            hm = _ms(h)
            present.add(hm)
            if prev is not None and hm != prev + 3_600_000:
                seg += 1      # gap (not downloaded by design, or missing): new segment
            prev = hm
            out = decode_bi5(f, symbol, hm)
            if out is None:
                continue
            t, b, a = out
            ts.append(t); bs.append(b); as_.append(a)
            ks.append(np.full(len(t), int(d.strftime("%Y%m%d")) * 10 + seg, dtype=np.int64))
    if not ts:
        raise FileNotFoundError(f"no {symbol} files in {raw_dir}")
    t = np.concatenate(ts); bid = np.concatenate(bs); ask = np.concatenate(as_); key = np.concatenate(ks)
    order = np.argsort(t, kind="stable")
    t, bid, ask, key = t[order], bid[order], ask[order], key[order]
    ok = (bid > 0) & (ask >= bid)
    t, bid, ask, key = t[ok], bid[ok], ask[ok], key[ok]
    changed = np.r_[True, (np.diff(bid) != 0) | (np.diff(ask) != 0)]
    return t[changed], bid[changed], ask[changed], key[changed], present


def window_table(days: list[dt.date], present: set) -> WindowTable:
    se, st, en, fd, exc = [], [], [], [], []
    for d in days:
        for w in SS.windows_for(d):
            reason = ""
            if d in SS.MARKET_HOLIDAYS:
                reason = "MARKET_HOLIDAY"
            elif w.session == "TOKYO" and d in SS.TOKYO_HOLIDAYS:
                reason = "TOKYO_HOLIDAY"
            else:
                h = (w.start_utc - dt.timedelta(hours=1)).replace(minute=0)
                while h < w.end_utc:
                    if _ms(h) not in present:
                        reason = f"MISSING_HOUR {h:%Y-%m-%d %H}:00Z"
                        break
                    h += dt.timedelta(hours=1)
            if reason:
                exc.append((d.isoformat(), w.session, reason))
                continue
            se.append(SS.SESSIONS.index(w.session)); st.append(_ms(w.start_utc)); en.append(_ms(w.end_utc))
            fd.append(int(d.strftime("%Y%m%d")))
    return WindowTable(np.array(se), np.array(st, np.int64), np.array(en, np.int64), np.array(fd), exc)


def in_session(t: np.ndarray, wt: WindowTable, s: int) -> tuple[np.ndarray, np.ndarray]:
    """(member mask, window start ms) of times `t` for session index s."""
    m = wt.session == s
    st, en = wt.start[m], wt.end[m]
    o = np.argsort(st); st, en = st[o], en[o]
    k = np.searchsorted(st, t, side="right") - 1
    kk = np.clip(k, 0, None)
    inside = (k >= 0) & (t < en[kk]) if len(st) else np.zeros(len(t), bool)
    return inside, np.where(inside, st[kk] if len(st) else 0, -1)


def event_mask(t: np.ndarray, days: list[dt.date]) -> np.ndarray:
    iv = sorted((_ms(a), _ms(b)) for d in days for a, b in SS.event_windows_for(d))
    if not iv:
        return np.zeros(len(t), bool)
    st = np.array([a for a, _ in iv], np.int64); en = np.array([b for _, b in iv], np.int64)
    k = np.searchsorted(st, t, side="right") - 1
    return (k >= 0) & (t < en[np.clip(k, 0, None)])


def make_ticks(sym, t, bid, ask, key, scenario):
    mult = SCENARIOS[scenario][0]
    if mult is None:
        return Ticks(sym, t, bid, ask, key)
    mid = (bid + ask) / 2.0
    half = (ask - bid) * TICKMILL_SPREAD_SCALE[sym] * mult / 2.0
    return Ticks(sym, t, mid - half, mid + half, key)


def setup_data(raw_dir: Path, days: list[dt.date], scenarios=("BASELINE",)):
    info = {}
    for sym in SYMBOLS:
        t, bid, ask, key, present = load_raw(raw_dir, sym, days)
        wt = window_table(days, present)
        allowed = np.zeros(len(t), bool)
        for s in range(len(SS.SESSIONS)):
            allowed |= in_session(t, wt, s)[0]
        _ALLOWED[sym] = allowed
        for sc in scenarios:
            _TK[(sym, sc)] = make_ticks(sym, t, bid, ask, key, sc)
        expected = {_ms(h) for d in days if d not in SS.MARKET_HOLIDAYS for h in SS.download_hours_utc(d)}
        info[sym] = {"quotes": int(len(t)), "segments": int(len(np.unique(key))),
                     "fx_days": int(len(np.unique(key // 10))), "hours_present": len(present),
                     "hours_expected": len(expected),
                     "hours_missing": sorted(dt.datetime.fromtimestamp(h / 1000, dt.timezone.utc).strftime("%Y-%m-%d %H")
                                             for h in expected - present),
                     "windows_admissible": int(len(wt.start)), "windows_excluded": wt.excluded,
                     "quotes_in_windows": int(allowed.sum())}
        info[sym]["_wt"] = wt
    return info


# ------------------------------------------------------------------ strategies
def _filter(sig, allowed):
    keep = allowed[sig.idx]
    sig.idx = sig.idx[keep]; sig.direction = sig.direction[keep]
    for a in ("sl_ticks", "tp_ticks", "entry_px"):
        v = getattr(sig, a, None)
        if v is not None:
            setattr(sig, a, v[keep])
    return sig


def run_family(sym, scenario, family, params) -> Trades:
    tk = _TK[(sym, scenario)]
    ex = SCENARIOS[scenario][1](sym)
    cap = SPREAD_CAP[sym]
    allowed = _ALLOWED[sym]
    if family == "STR13_TOD":
        # A5: half-hour-slot sign trained on DEV days only (t >= 2.0, as in A1);
        # a slot is traded only if its first quote is session-allowed.
        dev = [int(d.strftime("%Y%m%d")) * 10 + g for d in SS.SPLITS["DEV"] for g in range(10)]
        tr, _ = C.str13_tod(tk, dev, tmin=2.0, ex=ex)
        ok = allowed[np.clip(np.searchsorted(tk.t, tr.signal_t), 0, len(tk) - 1)] if len(tr) else np.zeros(0, bool)
        return Trades(tr.symbol, *(getattr(tr, f)[ok] for f in _TR_FIELDS))
    if family in ("STR16_ENV", "STR16_MA"):
        return C.run_str16(tk, ex, spread_cap=cap, allowed=allowed, **params)
    if family == "S1_EXISTING":
        sig = S.s1_existing(tk, **params)
    elif family == "S2_EXISTING":
        sig = S.s2_existing(tk, **params)
    elif family == "STR05_SNAP":
        p = dict(params); w = p.pop("w")
        sig = C.str05_snap(tk, S._window_move(tk, w), S.rolling_sigma(tk, w), _prior_move(tk, w),
                           S.rolling_sigma(tk, 60_000), spread_cap=cap, **p)
    else:
        sigma = S.rolling_sigma(tk, 1000)
        p = dict(params)
        if family == "STR03_BRK":
            sig = C.str03_breakout(tk, sigma, spread_cap=cap, **p)
        elif family == "STR04_NORM":
            p["fr"] = tuple(p["fr"])
            sig = C.str04_norm(tk, sigma, spread_cap=cap, **p)
        elif family == "STR06_IMB":
            sig = C.str06_imbalance(tk, sigma, spread_cap=cap, **p)
        else:
            raise ValueError(family)
    return run(tk, _filter(sig, allowed), ex)


# ------------------------------------------------------------------ labelling
def label_trades(tr: Trades, sym: str, wt: WindowTable, days: list[dt.date], dev_spread_p99: dict | None):
    """Per-trade labels. Session membership is by signal time. Returns dict of arrays."""
    tk = _TK[(sym, "BASELINE")]
    n = len(tr)
    st = tr.signal_t.astype(np.int64)
    i = np.clip(np.searchsorted(tk.t, st, side="right") - 1, 0, None)
    spread = (tk.ask[i] - tk.bid[i]) / TRADE_TICK[sym]
    fxday = (tr.day // 10).astype(np.int64)
    dates = [dt.date(int(x) // 10000, int(x) // 100 % 100, int(x) % 100) for x in fxday]
    weekday = np.array([d.weekday() for d in dates], int)
    split = np.array([split_of(d) or "" for d in dates])
    week = np.array([d.isocalendar()[0] * 100 + d.isocalendar()[1] for d in dates], int)
    ev = event_mask(st, days)
    sess = {}
    for s, name in enumerate(SS.SESSIONS):
        member, wstart = in_session(st, wt, s)
        sub = np.where(member, (st - wstart) // SUB_MS, -1)
        abn = member & (spread > dev_spread_p99[sym][name]) if dev_spread_p99 else np.zeros(n, bool)
        sess[name] = {"member": member, "sub": sub, "abnormal": abn}
    any_abn = np.zeros(n, bool)
    for v in sess.values():
        any_abn |= v["abnormal"]
    # regime features at the signal quote (BASELINE quotes; A4.6 step 4)
    sig1 = S.rolling_sigma(tk, 1000)[i]
    j60 = np.searchsorted(tk.t, tk.t[i] - 60_000, side="left")
    rate = (i - j60).astype(float)
    trend = np.abs(S.window_move(tk, 60_000)[i]) / S.rolling_sigma(tk, 60_000)[i]
    gaps = np.r_[0, np.cumsum(np.diff(tk.t) > 1000)]
    stab = np.where(i > j60, (gaps[i] - gaps[np.clip(j60, 0, None)]) / np.maximum(i - j60, 1), np.nan)
    return {"spread": spread, "fxday": fxday, "weekday": weekday, "split": split, "week": week, "event": ev,
            "sess": sess, "any_abnormal": any_abn,
            "regime": {"volatility_sigma1s": sig1, "spread_ticks": spread, "quotes_per_60s": rate,
                       "trend_abs60_over_sigma60": trend, "gap_share_gt1s_60s": stab}}


def cohort_mask(lab, cohort: str, session: str | None):
    if session is None:   # pooled: every trade once
        member = np.zeros(len(lab["event"]), bool)
        for v in lab["sess"].values():
            member |= v["member"]
        abn = lab["any_abnormal"]
    else:
        member = lab["sess"][session]["member"]; abn = lab["sess"][session]["abnormal"]
    ev = lab["event"]
    prim_day = np.isin(lab["weekday"], PRIMARY_WD)
    if cohort == "PRIMARY":
        return member & ~ev & ~abn & prim_day
    if cohort == "ROBUSTNESS":
        return member & ~ev & ~abn & ~prim_day
    if cohort == "EVENT":
        return member & ev
    if cohort == "ABNORMAL":
        return member & ~ev & abn
    raise ValueError(cohort)


# ------------------------------------------------------------------ statistics
def sub(tr: Trades, m) -> Trades:
    return Trades(tr.symbol, tr.signal_t[m], tr.entry_t[m], tr.exit_t[m], tr.direction[m], tr.gross_ticks[m],
                  tr.net_ticks[m], tr.mid_ticks[m], tr.entry_spread_ticks[m], tr.exit_reason[m], tr.day[m])


def day_boot(net, fxday, boot, seed=7):
    days, inv = np.unique(fxday, return_inverse=True)
    sums = np.bincount(inv, weights=net, minlength=len(days)); cnts = np.bincount(inv, minlength=len(days))
    rng = np.random.default_rng(seed)
    pick = rng.integers(0, len(days), (boot, len(days)))
    s = sums[pick].sum(1); c = cnts[pick].sum(1)
    return np.where(c > 0, s / np.maximum(c, 1), 0.0)


def stats(tr: Trades, boot=0) -> dict:
    n = len(tr)
    if n == 0:
        return {"trades": 0}
    net, gross = tr.net_ticks, tr.gross_ticks
    hold = tr.hold_s()
    eq = np.cumsum(net)
    dd = float(np.max(np.maximum.accumulate(np.r_[0, eq]) - np.r_[0, eq]))
    pos, neg = net[net > 0].sum(), -net[net < 0].sum()
    fxday = tr.day // 10
    out = {
        "trades": int(n), "fx_days": int(len(np.unique(fxday))),
        "win_rate": round(float(np.mean(net > 0)), 4),
        "net_mean_ticks": round(float(net.mean()), 3), "gross_mean_ticks": round(float(gross.mean()), 3),
        "mid_move_mean_ticks": round(float(tr.mid_ticks.mean()), 3),
        "entry_spread_mean_ticks": round(float(tr.entry_spread_ticks.mean()), 3),
        "spread_cost_mean_ticks": round(float((tr.mid_ticks - gross).mean()), 3),
        "commission_ticks": 6.0,
        "net_total_ticks": round(float(net.sum()), 1),
        "profit_factor": round(float(pos / neg), 3) if neg > 0 else None,
        "max_drawdown_ticks": round(dd, 1),
        "hold_mean_s": round(float(hold.mean()), 2), "hold_median_s": round(float(np.median(hold)), 2),
        "hold_p90_s": round(float(np.percentile(hold, 90)), 2), "hold_p99_s": round(float(np.percentile(hold, 99)), 2),
        "closed_within_s": {str(s): round(float(np.mean(hold <= s)), 3) for s in (1, 5, 10, 30, 60)},
        "exit_mix": {k: round(float(np.mean(tr.exit_reason == v)), 3) for k, v in
                     (("stop", 0), ("target", 1), ("time", 2), ("thesis", 3), ("data_end", 4))},
    }
    if boot and out["fx_days"] >= 2:
        means = day_boot(net, fxday, boot)
        out["net_mean_ci95"] = [round(float(np.percentile(means, 2.5)), 3), round(float(np.percentile(means, 97.5)), 3)]
        out["p_one_sided"] = float(np.mean(means <= 0))
        out["_boot"] = means
    return out


def holm(pvals: dict, alpha=ALPHA_ONE_SIDED) -> dict:
    """Holm step-down. Returns key -> (rejected, holm_level)."""
    keys = sorted(pvals, key=lambda k: pvals[k])
    m = len(keys); out = {}; stop = False
    for r, k in enumerate(keys):
        lvl = alpha / (m - r)
        rej = (not stop) and pvals[k] <= lvl
        if not rej:
            stop = True
        out[k] = (rej, lvl)
    return out


def week_positive_share(net, week):
    if len(net) == 0:
        return None, 0
    wk, inv = np.unique(week, return_inverse=True)
    s = np.bincount(inv, weights=net)
    return round(float(np.mean(s > 0)), 3), int(len(wk))


# ------------------------------------------------------------------ phase 1
_WORK_FAMILY = [None]


def _eval_dev(args):
    sym, family, params = args
    if _WORK_FAMILY[0] != (sym, family):
        S.clear_cache(); _WORK_FAMILY[0] = (sym, family)
    tr = run_family(sym, "BASELINE", family, params)
    return sym, family, params, tr


def phase1(raw_dir: Path, out: Path, workers: int):
    days = SS.SPLITS["DEV"]
    info = setup_data(raw_dir, days)
    p99 = dev_spread_p99(info)
    jobs = [(sym, fam, p) for sym in SYMBOLS for fam, g in grid().items() for p in g]
    # Checkpoint: one JSON line per finished grid point, so an interrupted run
    # resumes. Results are deterministic, so a resumed run equals a single run.
    ck = out / "phase1_checkpoint.jsonl"
    key = lambda sym, fam, p: json.dumps([sym, fam, p], sort_keys=True, default=str)
    done = {}
    if ck.exists():
        for line in ck.read_text().splitlines():
            r = json.loads(line); done[key(r["symbol"], r["family"], r["params"])] = r
    todo = [j for j in jobs if key(*j) not in done]
    print(f"phase1: {len(jobs)} grid points, {len(done)} checkpointed, {len(todo)} to run", flush=True)
    t0 = time.time()
    with ck.open("a") as fh, ProcessPoolExecutor(workers, mp_context=mp.get_context("fork")) as ex:
        for n, (sym, fam, p, tr) in enumerate(ex.map(_eval_dev, todo, chunksize=1), 1):
            lab = label_trades(tr, sym, info[sym]["_wt"], days, p99)
            m = cohort_mask(lab, "PRIMARY", None)
            r = {"symbol": sym, "family": fam, "params": p, "dev_primary_pooled": stats(sub(tr, m))}
            fh.write(json.dumps(r, default=str) + "\n"); fh.flush()
            done[key(sym, fam, p)] = json.loads(json.dumps(r, default=str))
            print(f"phase1 {n}/{len(todo)} {sym} {fam} {time.time() - t0:.0f}s", flush=True)
    rows = [done[key(*j)] for j in jobs]
    sel = {}
    for sym in SYMBOLS:
        for fam in grid():
            rs = [r for r in rows if r["symbol"] == sym and r["family"] == fam]
            elig = [r for r in rs if r["dev_primary_pooled"].get("trades", 0) >= MIN_DEV_TRADES]
            if not elig:
                sel[f"{sym}|{fam}"] = {"status": "INCONCLUSIVE_DEV_TRADES", "params": None,
                                       "max_dev_trades": max(r["dev_primary_pooled"].get("trades", 0) for r in rs)}
                continue
            best = max(elig, key=lambda r: r["dev_primary_pooled"]["net_mean_ticks"])
            sel[f"{sym}|{fam}"] = {"status": "SELECTED", "params": best["params"],
                                   "dev_primary_pooled": best["dev_primary_pooled"]}
    clean = {s: {k: v for k, v in i.items() if not k.startswith("_")} for s, i in info.items()}
    (out / "phase1_dev_grid.json").write_text(json.dumps(rows, indent=1, default=str))
    (out / "phase1_selection.json").write_text(json.dumps({"data": clean, "dev_spread_p99": p99, "selection": sel},
                                                          indent=1, default=str))
    return sel, p99


def dev_spread_p99(info) -> dict:
    """A4.3 ABNORMAL threshold: 99th pct of DEV quote spreads per symbol x session (BASELINE quotes)."""
    out = {}
    for sym in SYMBOLS:
        tk = _TK[(sym, "BASELINE")]
        sp = (tk.ask - tk.bid) / TRADE_TICK[sym]
        out[sym] = {}
        for s, name in enumerate(SS.SESSIONS):
            m = in_session(tk.t, info[sym]["_wt"], s)[0]
            out[sym][name] = float(np.percentile(sp[m], 99)) if m.any() else float("inf")
    return out


# ------------------------------------------------------------------ phase 2
_TR_FIELDS = ("signal_t", "entry_t", "exit_t", "direction", "gross_ticks", "net_ticks", "mid_ticks",
              "entry_spread_ticks", "exit_reason", "day")
_P2_CACHE: list = [None]


def _p2_path(args) -> Path:
    import hashlib
    h = hashlib.sha256(json.dumps(list(args), sort_keys=True, default=str).encode()).hexdigest()[:20]
    return _P2_CACHE[0] / f"{args[0]}_{args[1]}_{args[2]}_{h}.npz"


def _load_trades(sym: str, path: Path) -> Trades:
    z = np.load(path)
    return Trades(sym, *(z[f] for f in _TR_FIELDS))


def _eval_full(args):
    """Runs one phase-2 job and writes its trades to the per-job cache (an
    interrupted run resumes; results are deterministic). Returns only the path,
    so large trade arrays are not pickled between processes."""
    sym, scenario, family, params = args
    path = _p2_path(args)
    if not path.exists():
        if _WORK_FAMILY[0] != (sym, scenario, family):
            S.clear_cache(); _WORK_FAMILY[0] = (sym, scenario, family)
        tr = run_family(sym, scenario, family, params)
        tmp = path.with_name(path.stem + ".tmp.npz")
        np.savez(tmp, **{f: getattr(tr, f) for f in _TR_FIELDS})
        tmp.replace(path)
    return args, path


def sibling_tf(params):
    q = dict(params); q["tf_min"] = 5 if params["tf_min"] == 1 else 1
    return q


def phase2(raw_dir: Path, out: Path, sel: dict, p99: dict, workers: int):
    days = [d for v in SS.SPLITS.values() for d in v]
    info = setup_data(raw_dir, days, scenarios=tuple(SCENARIOS))
    jobs = []
    for key, s in sel.items():
        if s["status"] != "SELECTED":
            continue
        sym, fam = key.split("|")
        cfgs = [("SELECTED", s["params"])]
        if fam == "STR16_MA":
            cfgs.append(("SIBLING_TF", sibling_tf(s["params"])))
        for tag, p in cfgs:
            for sc in SCENARIOS:
                jobs.append((sym, sc, fam, p, tag))
    results = {}
    _P2_CACHE[0] = out / "phase2_cache"; _P2_CACHE[0].mkdir(exist_ok=True)
    todo = [j for j in jobs if not _p2_path(j[:4]).exists()]
    print(f"phase2: {len(jobs)} jobs, {len(jobs) - len(todo)} cached, {len(todo)} to run", flush=True)
    t0 = time.time()
    with ProcessPoolExecutor(workers, mp_context=mp.get_context("fork")) as ex:
        for n, ((sym, sc, fam, p), _path) in enumerate(ex.map(_eval_full, [j[:4] for j in todo], chunksize=1), 1):
            print(f"phase2 {n}/{len(todo)} {sym} {sc} {fam} {time.time() - t0:.0f}s", flush=True)
    for sym, sc, fam, p, tag in jobs:
        results[(sym, fam, tag, sc)] = (p, _load_trades(sym, _p2_path((sym, sc, fam, p))))
    np.savez_compressed(out / "trades_phase2.npz", **{
        "|".join(k): np.c_[v[1].signal_t, v[1].entry_t, v[1].exit_t, v[1].direction, v[1].gross_ticks,
                           v[1].net_ticks, v[1].mid_ticks, v[1].entry_spread_ticks, v[1].exit_reason, v[1].day]
        for k, v in results.items()})
    labels = {}
    for (sym, fam, tag, sc), (p, tr) in results.items():
        labels[(sym, fam, tag, sc)] = label_trades(tr, sym, info[sym]["_wt"], days, p99)
    report = {"data": {s: {k: v for k, v in i.items() if not k.startswith("_")} for s, i in info.items()},
              "dev_spread_p99": p99, "selection": sel, "combos": [], "timeframes": []}

    # ---- per strategy x symbol x session x split x cohort (+ regimes), BASELINE selected config
    forward = []
    for key, s in sel.items():
        if s["status"] != "SELECTED":
            continue
        sym, fam = key.split("|")
        p, tr = results[(sym, fam, "SELECTED", "BASELINE")]
        lab = labels[(sym, fam, "SELECTED", "BASELINE")]
        dev_prim = cohort_mask(lab, "PRIMARY", None) & (lab["split"] == "DEV")
        terc = {k: [float(x) for x in np.nanpercentile(v[dev_prim], [100 / 3, 200 / 3])] if dev_prim.any() else None
                for k, v in lab["regime"].items()}
        for sess in SS.SESSIONS:
            row = {"symbol": sym, "family": fam, "session": sess, "params": p, "experimental": fam in EXPERIMENTAL,
                   "splits": {}, "regimes": {}, "regime_terciles_dev": terc}
            for sp_ in SS.SPLITS:
                inspl = lab["split"] == sp_
                row["splits"][sp_] = {}
                for coh in ("PRIMARY", "ROBUSTNESS", "EVENT", "ABNORMAL"):
                    m = cohort_mask(lab, coh, sess) & inspl
                    st = stats(sub(tr, m), boot=2000 if coh == "PRIMARY" else 0)
                    st.pop("_boot", None)
                    row["splits"][sp_][coh] = st
                for sc in ("STRESS", "FAVOURABLE"):
                    ps, trs = results[(sym, fam, "SELECTED", sc)]
                    ls = labels[(sym, fam, "SELECTED", sc)]
                    m = cohort_mask(ls, "PRIMARY", sess) & (ls["split"] == sp_)
                    row["splits"][sp_][f"PRIMARY_{sc}"] = stats(sub(trs, m))
                prim = cohort_mask(lab, "PRIMARY", sess) & inspl
                row["regimes"][sp_] = {}
                for rk, rv in lab["regime"].items():
                    if terc[rk] is None:
                        continue
                    b = np.digitize(rv, terc[rk])
                    row["regimes"][sp_][rk] = {name: stats(sub(tr, prim & (b == i) & np.isfinite(rv)))
                                               for i, name in enumerate(("low", "mid", "high"))}
            val = row["splits"]["VAL"]["PRIMARY"]
            row["val_gate"] = bool(val.get("trades", 0) >= MIN_VAL_TRADES and val.get("net_mean_ticks", -1) > 0)
            if row["val_gate"] and fam not in EXPERIMENTAL:
                forward.append(row)
            report["combos"].append(row)

    # ---- TEST: Holm over all forwarded combinations, 10,000 FX-day resamples
    pv, boots = {}, {}
    for row in forward:
        sym, fam, sess = row["symbol"], row["family"], row["session"]
        p, tr = results[(sym, fam, "SELECTED", "BASELINE")]
        lab = labels[(sym, fam, "SELECTED", "BASELINE")]
        m = cohort_mask(lab, "PRIMARY", sess) & (lab["split"] == "TEST")
        st = stats(sub(tr, m), boot=BOOT)
        k = f"{sym}|{fam}|{sess}"
        boots[k] = st
        pv[k] = st.get("p_one_sided", 1.0)
    hres = holm(pv) if pv else {}
    for row in forward:
        k = f"{row['symbol']}|{row['family']}|{row['session']}"
        st = boots[k]; rej, lvl = hres[k]
        b = st.pop("_boot", None)
        stress = row["splits"]["TEST"]["PRIMARY_STRESS"]
        crit = {
            "trades>=100": st.get("trades", 0) >= MIN_TEST_TRADES,
            "fx_days>=10": st.get("fx_days", 0) >= MIN_TEST_DAYS,
            "net_mean>0": st.get("net_mean_ticks", -1) > 0,
            "holm_ci_low>0": bool(rej and st.get("net_mean_ticks", -1) > 0),
            "pf>=1.10": (st.get("profit_factor") or 0) >= 1.10,
            "stress_net>0": stress.get("trades", 0) > 0 and stress["net_mean_ticks"] > 0,
            "median_hold<=30s": st.get("trades", 0) > 0 and st["hold_median_s"] <= 30,
        }
        if not (crit["trades>=100"] and crit["fx_days>=10"]):
            verdict = "INCONCLUSIVE"
        else:
            verdict = "PASS" if all(crit.values()) else "FAIL"
        row["test"] = {"baseline": st, "holm_level_one_sided": lvl,
                       "holm_ci_low": round(float(np.percentile(b, 100 * lvl)), 3) if b is not None else None,
                       "criteria": crit, "verdict": verdict}
    for row in report["combos"]:
        if "test" not in row:
            row["test"] = {"verdict": "NOT_FORWARDED" if not row["experimental"] else "EXPERIMENTAL_NOT_ELIGIBLE"}

    # ---- A4.10 time-frame consistency (reported finding only)
    for (sym, fam, tag, sc), (p, tr) in results.items():
        if sc != "BASELINE":
            continue
        lab = labels[(sym, fam, tag, sc)]
        tf_label = f"M{p['tf_min']}" if "tf_min" in p else ("M1" if fam == "STR16_ENV" else "tick")
        for sess in SS.SESSIONS:
            prim = cohort_mask(lab, "PRIMARY", sess)
            buckets = [("whole", prim)] + [
                (f"+{30 * b:03d}-{30 * b + 30:03d}min", prim & (lab["sess"][sess]["sub"] == b))
                for b in range(int(lab["sess"][sess]["sub"].max()) + 1 if prim.any() else 0)]
            for bi, (bname, bm) in enumerate(buckets):
                ent = {"symbol": sym, "family": fam, "config": tag, "chart_tf": tf_label, "session": sess,
                       "subwindow": bname, "bucket": bi - 1, "splits": {},
                       "clock": subwindow_clock(sess, bi - 1) if bi else None}
                for sp_ in SS.SPLITS:
                    m = bm & (lab["split"] == sp_)
                    net = tr.net_ticks[m]
                    share, nweeks = week_positive_share(net, lab["week"][m])
                    st = stats(sub(tr, m), boot=1000)
                    st.pop("_boot", None)
                    ent["splits"][sp_] = {"trades": int(m.sum()), "net_mean_ticks": st.get("net_mean_ticks"),
                                          "net_mean_ci95": st.get("net_mean_ci95"),
                                          "week_positive_share": share, "weeks": nweeks}
                v = ent["splits"]
                ent["consistent"] = all(v[s]["trades"] >= MIN_TF_TRADES and (v[s]["net_mean_ticks"] or -1) > 0
                                        for s in SS.SPLITS)
                shares = [v[s]["week_positive_share"] for s in SS.SPLITS]
                ent["min_week_positive_share"] = min(x if x is not None else 0.0 for x in shares)
                report["timeframes"].append(ent)
    report["timeframes"].sort(key=lambda e: (e["consistent"], e["min_week_positive_share"]), reverse=True)
    report["consistent_time_ranges"] = merge_consistent_ranges(report["timeframes"])
    (out / "session_report.json").write_text(json.dumps(report, indent=1, default=str))
    return report


A4_SELECTION = Path(__file__).parent / "results_a4" / "phase1_selection.json"


def main_a5(raw_dir: Path, out: Path, workers: int):
    """Amendment A5: three exclusive sessions (TS_SESSION_SET=A5). No
    re-selection: parameters are frozen to the A4 DEV selection (A5.3); STR-13
    is added as an experimental diagnostic. Gates and verdicts are the A4 rules."""
    assert SS.SESSION_SET == "A5", "run with TS_SESSION_SET=A5"
    sel = json.loads(A4_SELECTION.read_text())["selection"]
    sel["EURUSD|STR13_TOD"] = {"status": "SELECTED", "params": {}}
    sel["XAUUSD|STR13_TOD"] = {"status": "SELECTED", "params": {}}
    info = setup_data(raw_dir, SS.SPLITS["DEV"])
    p99 = dev_spread_p99(info)
    _TK.clear(); _ALLOWED.clear()
    return phase2(raw_dir, out, sel, p99, workers)


def main(raw_dir, out_dir, stage, workers=4):
    t0 = time.time()
    out = Path(out_dir); out.mkdir(parents=True, exist_ok=True)
    if stage == "a5":
        rep = main_a5(Path(raw_dir), out, int(workers))
        print(json.dumps({"total_s": round(time.time() - t0, 1), "verdicts": [
            (r["symbol"], r["family"], r["session"], r["test"]["verdict"]) for r in rep["combos"]]}, indent=1), flush=True)
        return
    sel, p99 = phase1(Path(raw_dir), out, int(workers))
    print(json.dumps({"phase1_s": round(time.time() - t0, 1),
                      "selection": {k: (v["status"], v["params"], v.get("dev_primary_pooled", {}).get("net_mean_ticks"),
                                        v.get("dev_primary_pooled", {}).get("trades")) for k, v in sel.items()}},
                     indent=1, default=str), flush=True)
    if stage != "full":
        return
    _TK.clear(); _ALLOWED.clear()
    rep = phase2(Path(raw_dir), out, sel, p99, int(workers))
    print(json.dumps({"total_s": round(time.time() - t0, 1),
                      "verdicts": [(r["symbol"], r["family"], r["session"], r["test"]["verdict"]) for r in rep["combos"]
                                   if r["test"]["verdict"] not in ("NOT_FORWARDED",)]}, indent=1), flush=True)


if __name__ == "__main__":
    main(*sys.argv[1:5])
