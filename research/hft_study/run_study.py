"""Run the pre-registered seconds-horizon study (see PREREGISTRATION.md).

Usage: python -m hft_study.run_study <raw_dir> <cache_dir> <out_dir>
"""
from __future__ import annotations

import json
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

from . import catalog as C
from . import strategies as S
from .data import TRADE_TICK, Ticks, load_cached, week_of
from .sim import Execution, Trades, run

TRAIN, VALID, TEST = (1, 2, 3, 4), (5, 6), (7, 8)
BASE = Execution(latency_ms=150, extra_slip_ticks=0.0, commission_ticks=6.0, cooldown_ms=750)
STRESS_SLIP = {"EURUSD": 1.0, "XAUUSD": 5.0}
SPREAD_CAP = {"EURUSD": 12.0, "XAUUSD": 60.0}
MIN_TRAIN_TRADES = 150
N_FAMILIES = 13          # 6 original + 6 amendment-A1 + 1 amendment-A2 family (Bonferroni flag)
STR13_TMIN = 2.0

_TK: dict = {}


def stress(sym):
    return Execution(latency_ms=400, extra_slip_ticks=STRESS_SLIP[sym], commission_ticks=6.0, cooldown_ms=750)


def subset(tr: Trades, weeks) -> Trades:
    m = np.isin(week_of(tr.day), weeks)
    return Trades(tr.symbol, tr.signal_t[m], tr.entry_t[m], tr.exit_t[m], tr.direction[m], tr.gross_ticks[m],
                  tr.net_ticks[m], tr.mid_ticks[m], tr.entry_spread_ticks[m], tr.exit_reason[m], tr.day[m])


def stats(tr: Trades, boot=0, seed=7) -> dict:
    n = len(tr)
    if n == 0:
        return {"trades": 0}
    net, gross = tr.net_ticks, tr.gross_ticks
    hold = tr.hold_s()
    eq = np.cumsum(net)
    dd = float(np.max(np.maximum.accumulate(np.r_[0, eq]) - np.r_[0, eq]))
    pos, neg = net[net > 0].sum(), -net[net < 0].sum()
    out = {
        "trades": int(n), "days": int(len(np.unique(tr.day))),
        "win_rate": float(np.mean(net > 0)),
        "gross_mean_ticks": float(gross.mean()), "net_mean_ticks": float(net.mean()),
        "mid_move_mean_ticks": float(tr.mid_ticks.mean()),
        "entry_spread_mean_ticks": float(tr.entry_spread_ticks.mean()),
        "net_total_ticks": float(net.sum()),
        "profit_factor": float(pos / neg) if neg > 0 else None,
        "max_drawdown_ticks": dd,
        "hold_mean_s": float(hold.mean()), "hold_median_s": float(np.median(hold)),
        "hold_p90_s": float(np.percentile(hold, 90)), "hold_p99_s": float(np.percentile(hold, 99)),
        "closed_within_s": {str(s): float(np.mean(hold <= s)) for s in (1, 5, 10, 30, 60)},
        "exit_mix": {k: float(np.mean(tr.exit_reason == v)) for k, v in
                     (("stop", 0), ("target", 1), ("time", 2), ("thesis", 3))},
    }
    if boot:
        rng = np.random.default_rng(seed)
        days = np.unique(tr.day)
        by = [net[tr.day == d] for d in days]
        means = []
        for _ in range(boot):
            pick = rng.integers(0, len(days), len(days))
            arr = np.concatenate([by[i] for i in pick])
            means.append(arr.mean() if len(arr) else 0.0)
        out["net_mean_ci95"] = [float(np.percentile(means, 2.5)), float(np.percentile(means, 97.5))]
        # amendment A1 robustness flag: Bonferroni over N_FAMILIES families, one-sided 5%
        out["net_mean_bonferroni_low"] = float(np.percentile(means, 100 * 0.05 / N_FAMILIES))
    return out


def make_signals(sym, family, params):
    tk = _TK[sym]
    cap = SPREAD_CAP[sym]
    if family == "MOM_VOL":
        return S.mom_vol(tk, spread_cap=cap, **params)
    if family == "MR_VOL":
        return S.mom_vol(tk, spread_cap=cap, **params)
    if family == "LEADLAG":
        src = _TK["XAUUSD" if sym == "EURUSD" else "EURUSD"]
        return S.leadlag(tk, src, spread_cap=cap, sign=+1, **params)
    if family == "PULLBACK_VOL":
        return S.pullback_vol(tk, spread_cap=cap, **params)
    if family == "S1_EXISTING":
        return S.s1_existing(tk, **params)
    if family == "S2_EXISTING":
        return S.s2_existing(tk, **params)
    raise ValueError(family)


def _prior_move(tk, w_ms: int, span_ms: int = 60_000) -> np.ndarray:
    """Mid move (trade ticks) over [t-w-span, t-w]: the span *before* the shock window."""
    tick = TRADE_TICK[tk.symbol]
    j1 = np.searchsorted(tk.t, tk.t - w_ms, side="right") - 1
    j2 = np.searchsorted(tk.t, tk.t - w_ms - span_ms, side="right") - 1
    ok = (j2 >= 0) & (j1 >= 0)
    a, b = np.clip(j1, 0, None), np.clip(j2, 0, None)
    out = np.where(ok, (tk.mid[a] - tk.mid[b]) / tick, np.nan)
    out[(tk.day[a] != tk.day) | (tk.day[b] != tk.day)] = np.nan
    return out


CATALOG = ("STR03_BRK", "STR04_NORM", "STR05_SNAP", "STR06_IMB", "STR16_ENV", "STR16_MA")


def run_family(sym, family, params, ex):
    """Simulated trades for one configuration under execution model `ex`.
    Returns (Trades, raw_signal_count). STR16 needs `ex` inside signal generation
    (pending-order modify latency), so all families go through this one entry point."""
    tk = _TK[sym]
    cap = SPREAD_CAP[sym]
    if family not in CATALOG:
        sig = make_signals(sym, family, params)
        return run(tk, sig, ex), int(len(sig.idx))
    if family in ("STR16_ENV", "STR16_MA"):
        tr = C.run_str16(tk, ex, spread_cap=cap, **params)
        return tr, int(len(tr))
    if family == "STR05_SNAP":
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
        else:
            sig = C.str06_imbalance(tk, sigma, spread_cap=cap, **p)
    return run(tk, sig, ex), int(len(sig.idx))


def all_grids():
    return {**S.GRID, **C.GRID}


def eval_config(args):
    sym, family, params = args
    tr, nsig = run_family(sym, family, params, BASE)
    res = {"symbol": sym, "family": family, "params": params,
           "raw_signals": nsig}
    for name, wk in (("train", TRAIN), ("valid", VALID), ("test", TEST)):
        res[name] = stats(subset(tr, wk))
    res["weekly_net_mean"] = {int(w): (float(subset(tr, (w,)).net_ticks.mean()) if len(subset(tr, (w,))) else None)
                              for w in range(1, 9)}
    res["weekly_trades"] = {int(w): int(len(subset(tr, (w,)))) for w in range(1, 9)}
    return res


# Amendment A3: Tickmill Raw spread scenario (secondary; primary uses Dukascopy quotes as recorded).
# Each quote keeps its Dukascopy mid; its spread is multiplied by the ratio of Tickmill Raw's
# published typical spread to Dukascopy's full-sample median spread, so widening events keep
# their relative shape. EURUSD: 1 tick (0.1 pip) / 3.0 ticks. XAUUSD: 9 ticks ($0.09) / 50.7 ticks.
TICKMILL_SPREAD_SCALE = {"EURUSD": 1.0 / 3.0, "XAUUSD": 9.0 / 50.7}
SPREAD_MODEL = os.environ.get("HFT_SPREAD_MODEL", "dukascopy")


def apply_spread_model(tk, model):
    if model == "dukascopy":
        return tk
    if model != "tickmill_scaled":
        raise ValueError(model)
    mid = (tk.bid + tk.ask) / 2.0
    half = (tk.ask - tk.bid) * TICKMILL_SPREAD_SCALE[tk.symbol] / 2.0
    return Ticks(tk.symbol, tk.t, mid - half, mid + half, tk.day)


def _init(raw, cache):
    for sym in ("EURUSD", "XAUUSD"):
        _TK[sym] = apply_spread_model(load_cached(Path(raw), Path(cache), sym), SPREAD_MODEL)


def main(raw, cache, outdir):
    out = Path(outdir); out.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    _init(raw, cache)
    data_summary = {}
    for sym, tk in _TK.items():
        wk = week_of(tk.day)
        sp = (tk.ask - tk.bid) / TRADE_TICK[sym]
        data_summary[sym] = {
            "quotes": int(len(tk)), "days": int(len(np.unique(tk.day))),
            "quotes_per_week": {int(w): int(np.sum(wk == w)) for w in range(1, 9)},
            "median_spread_ticks": float(np.median(sp)), "p90_spread_ticks": float(np.percentile(sp, 90)),
            "median_quote_gap_ms": float(np.median(np.diff(tk.t))),
        }
    jobs = []
    for sym in ("EURUSD", "XAUUSD"):
        jobs.append((sym, "S1_EXISTING", {}))
        jobs.append((sym, "S2_EXISTING", {}))
        for fam, grid in all_grids().items():
            for p in grid:
                jobs.append((sym, fam, p))
    with ProcessPoolExecutor(4, initializer=_init, initargs=(raw, cache)) as ex:
        results = list(ex.map(eval_config, jobs, chunksize=4))
    (out / "all_configs.json").write_text(json.dumps(results, indent=1))

    # ---- selection: train -> top 3 (min trades) -> best on validation -> test once
    selected = []
    for sym in ("EURUSD", "XAUUSD"):
        for fam in ["S1_EXISTING", "S2_EXISTING", *all_grids()]:
            rs = [r for r in results if r["symbol"] == sym and r["family"] == fam]
            elig = [r for r in rs if r["train"].get("trades", 0) >= MIN_TRAIN_TRADES]
            if not elig:
                selected.append({"symbol": sym, "family": fam, "status": "NO_CONFIG_WITH_ENOUGH_TRAIN_TRADES",
                                 "best_train": max(rs, key=lambda r: r["train"].get("net_mean_ticks", -1e9))})
                continue
            top = sorted(elig, key=lambda r: r["train"]["net_mean_ticks"], reverse=True)[:3]
            best = max(top, key=lambda r: r["valid"].get("net_mean_ticks", -1e9))
            # walk-forward: for test week w, choose best on the 4 preceding weeks
            wf = {}
            for w in (5, 6, 7, 8):
                prev = tuple(range(w - 4, w))
                def prev_mean(r):
                    tot = sum((r["weekly_net_mean"][x] or 0) * r["weekly_trades"][x] for x in prev)
                    cnt = sum(r["weekly_trades"][x] for x in prev)
                    return tot / cnt if cnt >= MIN_TRAIN_TRADES else -1e9
                pick = max(rs, key=prev_mean)
                wf[w] = {"params": pick["params"], "net_mean_ticks": pick["weekly_net_mean"][w],
                         "trades": pick["weekly_trades"][w]}
            selected.append({"symbol": sym, "family": fam, "status": "SELECTED", "config": best, "walk_forward": wf})

    # ---- holdout detail with bootstrap and stress for each selected config
    final = []
    for s in selected:
        if s["status"] != "SELECTED":
            final.append(s); continue
        sym, fam, params = s["symbol"], s["family"], s["config"]["params"]
        base, _ = run_family(sym, fam, params, BASE)
        strs, _ = run_family(sym, fam, params, stress(sym))
        test_b = stats(subset(base, TEST), boot=5000)
        test_s = stats(subset(strs, TEST))
        wf_pos = sum(1 for v in s["walk_forward"].values() if (v["net_mean_ticks"] or -1) > 0)
        crit = {
            "trades>=150": test_b.get("trades", 0) >= 150,
            "net_mean>0_and_ci_low>0": test_b.get("trades", 0) > 0 and test_b["net_mean_ticks"] > 0
            and test_b["net_mean_ci95"][0] > 0,
            "pf>=1.10": (test_b.get("profit_factor") or 0) >= 1.10,
            "walk_forward_pos>=3of4": wf_pos >= 3,
            "stress_net_mean>0": test_s.get("trades", 0) > 0 and test_s["net_mean_ticks"] > 0,
            "median_hold<=30s": test_b.get("trades", 0) > 0 and test_b["hold_median_s"] <= 30,
        }
        final.append({**s, "test_base": test_b, "test_stress": test_s, "walk_forward_positive_weeks": wf_pos,
                      "criteria": crit, "PASSED": all(crit.values()),
                      "all_weeks_base": stats(base)})
    # ---- STR-13 diagnostic (not eligible for seconds-horizon selection; A1 item 5)
    str13 = {}
    for sym in ("EURUSD", "XAUUSD"):
        tk = _TK[sym]
        train_days = np.unique(tk.day[np.isin(week_of(tk.day), TRAIN)])
        tr, sign_map = C.str13_tod(tk, train_days, tmin=STR13_TMIN, ex=BASE)
        str13[sym] = {"slots_with_sign": {str(k): v for k, v in sign_map.items()},
                      "train": stats(subset(tr, TRAIN)), "valid": stats(subset(tr, VALID)),
                      "test": stats(subset(tr, TEST), boot=5000),
                      "note": "diagnostic only; holds a full 30-min slot so criterion 6 cannot be met"}
    report = {"spread_model": SPREAD_MODEL, "data": data_summary, "str13_diagnostic": str13, "execution_base": BASE.__dict__, "stress_slip": STRESS_SLIP,
              "spread_cap": SPREAD_CAP, "runtime_s": round(time.time() - t0, 1), "selected": final}
    (out / "study_report.json").write_text(json.dumps(report, indent=1, default=str))
    print(json.dumps({"runtime_s": report["runtime_s"],
                      "summary": [(f["symbol"], f["family"], f.get("PASSED"), f.get("test_base", {}).get("net_mean_ticks"),
                                   f.get("test_base", {}).get("trades")) for f in final]}, indent=1))


if __name__ == "__main__":
    main(*sys.argv[1:4])
