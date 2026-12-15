"""Tick-level trade simulator for seconds-horizon strategies.

Conventions (see PREREGISTRATION.md):
- Entry: market order sent at the signal tick, filled at ask/bid of the first
  quote with t >= signal_t + latency_ms. An adverse extra slippage (ticks) is
  added per side in the stress case.
- Server-side stop / trailing stop: triggered by the first quote crossing the
  stop level that was in force *before* that quote (the trailing level is
  updated from completed quotes only); filled at that quote's bid/ask, so gaps
  are paid in full.
- Take-profit (server-side limit): filled at the TP price when the quote
  reaches it (no price improvement assumed).
- EA-side exits (time stop, thesis/reversal flags): close sent at the trigger
  quote, filled at the first quote with t >= trigger_t + latency_ms.
- One position at a time per strategy; a new entry needs the previous trade
  closed and the cooldown elapsed since the previous entry signal.
- Commission is charged in trade ticks per round turn.
- Full fills assumed (no partial fills/rejections): this is optimistic.
- A position never runs into another day/segment's quotes (amendment A4):
  if no exit has triggered by the last quote of the entry's `day` segment,
  it is closed at that quote (exit reason 4, "data_end"). Earlier studies
  used separate 07-17 UTC days, where this boundary is essentially never hit.
"""
from __future__ import annotations

from dataclasses import dataclass, field

import numpy as np

from .data import TRADE_TICK, Ticks


@dataclass(frozen=True)
class ExitRules:
    sl_ticks: float                  # initial server stop distance (> 0)
    tp_ticks: float = 0.0            # 0 = no take-profit
    trail_start_ticks: float = 0.0   # 0 = no trailing
    trail_dist_ticks: float = 0.0
    max_hold_ms: int = 60_000
    # Amendment A1 (STR-16 only): trail from the first quote with no profit
    # threshold, and/or apply the EA->server modify latency to the trailing level
    # (the level in force at a quote uses only quotes at least trail_lag_ms older).
    trail_always: bool = False
    trail_lag_ms: int = 0


@dataclass(frozen=True)
class Execution:
    latency_ms: int = 150
    extra_slip_ticks: float = 0.0    # per side, adverse
    commission_ticks: float = 6.0    # round turn (Tickmill Raw USD 3/lot/side)
    cooldown_ms: int = 750


@dataclass
class Trades:
    symbol: str
    signal_t: np.ndarray
    entry_t: np.ndarray
    exit_t: np.ndarray
    direction: np.ndarray
    gross_ticks: np.ndarray          # bid/ask P&L incl. spread, before commission/extra slip
    net_ticks: np.ndarray
    mid_ticks: np.ndarray            # mid-to-mid move (no spread), diagnostic
    entry_spread_ticks: np.ndarray
    exit_reason: np.ndarray          # 0 SL/trail, 1 TP, 2 time, 3 thesis
    day: np.ndarray
    meta: dict = field(default_factory=dict)

    def __len__(self):
        return len(self.net_ticks)

    def hold_s(self):
        return (self.exit_t - self.entry_t) / 1000.0


EXIT_NAMES = {0: "stop", 1: "target", 2: "time", 3: "thesis", 4: "data_end"}


_SEG_CACHE: dict = {}


def _seg_ends(day: np.ndarray) -> np.ndarray:
    """Last index of each day segment. Cached per array, because STR-16 calls
    simulate() once per trade and recomputing this is O(n) each time."""
    k = (id(day), len(day))
    hit = _SEG_CACHE.get(k)
    if hit is not None and hit[0] is day:
        return hit[1]
    n = len(day)
    v = np.r_[np.flatnonzero(np.diff(day) != 0), n - 1] if n else np.zeros(0, np.int64)
    if len(_SEG_CACHE) > 64:
        _SEG_CACHE.clear()
    _SEG_CACHE[k] = (day, v)
    return v


def simulate(tk: Ticks, sig_idx: np.ndarray, sig_dir: np.ndarray, rules: ExitRules, ex: Execution,
             exit_long_flag: np.ndarray | None = None, exit_short_flag: np.ndarray | None = None,
             sl_arr: np.ndarray | None = None, tp_arr: np.ndarray | None = None,
             entry_px: np.ndarray | None = None) -> Trades:
    """entry_px (optional, per signal): a server-side pending order already
    triggered on the signal quote at this price; no entry latency is added."""
    tick = TRADE_TICK[tk.symbol]
    t, bid, ask = tk.t, tk.bid, tk.ask
    n = len(t)
    out = {k: [] for k in ("st", "et", "xt", "d", "g", "net", "mid", "spr", "why", "day")}
    busy_until = -1
    last_signal_t = -10**18
    order = np.argsort(sig_idx, kind="stable")
    sig_idx = sig_idx[order]; sig_dir = sig_dir[order]
    sls = sl_arr[order] if sl_arr is not None else np.full(len(sig_idx), rules.sl_ticks)
    tps = tp_arr[order] if tp_arr is not None else np.full(len(sig_idx), rules.tp_ticks)
    eps = entry_px[order] if entry_px is not None else np.full(len(sig_idx), np.nan)
    seg_ends = _seg_ends(tk.day)
    for i, d, sl_t, tp_t, epx in zip(sig_idx, sig_dir, sls, tps, eps):
        st = t[i]
        if st < busy_until or st - last_signal_t < ex.cooldown_ms or d == 0:
            continue
        server_entry = np.isfinite(epx)
        e = i if server_entry else int(np.searchsorted(t, st + ex.latency_ms, side="left"))
        if e >= n or tk.day[e] != tk.day[i]:
            continue  # no fill inside the session/day: order not executed
        last_signal_t = st
        slip = ex.extra_slip_ticks * tick
        if server_entry:
            entry = (epx + slip) if d > 0 else (epx - slip)
        else:
            entry = (ask[e] + slip) if d > 0 else (bid[e] - slip)
        et = t[e]
        hi = int(np.searchsorted(t, et + rules.max_hold_ms + 5 * ex.latency_ms + 60_000, side="right"))
        seg_end = int(seg_ends[np.searchsorted(seg_ends, e)])
        hi = min(hi, seg_end + 1)
        w = slice(e + 1, hi)
        tb, bb, aa = t[w], bid[w], ask[w]
        if len(tb) == 0:
            continue
        # Mark price for the stop logic: bid for longs, ask for shorts.
        mark = bb if d > 0 else aa
        fav = (mark - entry) * d                      # favourable excursion in price, per quote
        sl_lvl = -sl_t * tick              # relative to entry, in favourable units
        stop_rel = np.full(len(tb), sl_lvl)
        if rules.trail_dist_ticks > 0 and (rules.trail_start_ticks > 0 or rules.trail_always):
            if rules.trail_lag_ms > 0:
                pm = np.maximum.accumulate(fav)
                k_known = np.searchsorted(tb, tb - rules.trail_lag_ms, side="right") - 1
                peak_prev = np.where(k_known >= 0, pm[np.clip(k_known, 0, None)], -np.inf)
            else:
                peak_prev = np.maximum.accumulate(np.r_[-np.inf, fav[:-1]])  # completed quotes only
            active = np.ones(len(tb), bool) if rules.trail_always else \
                peak_prev >= rules.trail_start_ticks * tick
            trail = peak_prev - rules.trail_dist_ticks * tick
            stop_rel = np.where(active, np.maximum(sl_lvl, trail), sl_lvl)
        stop_hit = np.flatnonzero(fav <= stop_rel)
        tp_hit = np.flatnonzero(fav >= tp_t * tick) if tp_t > 0 else np.array([], int)
        time_hit = np.flatnonzero(tb >= et + rules.max_hold_ms)
        thesis_hit = np.array([], int)
        flag = exit_long_flag if d > 0 else exit_short_flag
        if flag is not None:
            thesis_hit = np.flatnonzero(flag[w])
        cands = []
        if len(stop_hit): cands.append((tb[stop_hit[0]], 0, stop_hit[0]))
        if len(tp_hit): cands.append((tb[tp_hit[0]], 1, tp_hit[0]))
        if len(time_hit): cands.append((tb[time_hit[0]], 2, time_hit[0]))
        if len(thesis_hit): cands.append((tb[thesis_hit[0]], 3, thesis_hit[0]))
        if not cands:
            # data for this segment ends first: close at its last quote (no later quote exists)
            cands.append((tb[-1], 4, len(tb) - 1))
        trig_t, why, j = min(cands, key=lambda c: (c[0], c[1]))
        if why == 4:
            px = bb[j] if d > 0 else aa[j]; xt = tb[j]
        elif why == 0:      # server stop: fill at the crossing quote
            px = bb[j] if d > 0 else aa[j]; xt = tb[j]
        elif why == 1:    # server limit: fill at TP price
            px = entry + d * tp_t * tick; xt = tb[j]
        else:             # EA-side close with latency
            k = int(np.searchsorted(t, trig_t + ex.latency_ms, side="left"))
            if k > seg_end:
                k = seg_end
            px = bid[k] if d > 0 else ask[k]; xt = t[k]
        px = px - slip if d > 0 else px + slip
        gross = (px - entry) * d / tick + 2 * ex.extra_slip_ticks  # report gross before stress slip
        net = (px - entry) * d / tick - ex.commission_ticks
        k_mid = int(np.searchsorted(t, xt, side="left")); k_mid = min(k_mid, n - 1)
        mid_move = (((bid[k_mid] + ask[k_mid]) - (bid[e] + ask[e])) / 2) * d / tick
        out["st"].append(st); out["et"].append(et); out["xt"].append(xt); out["d"].append(d)
        out["g"].append(gross); out["net"].append(net); out["mid"].append(mid_move)
        out["spr"].append((ask[e] - bid[e]) / tick); out["why"].append(why); out["day"].append(tk.day[e])
        busy_until = xt
    a = {k: np.asarray(v) for k, v in out.items()}
    return Trades(tk.symbol, a["st"], a["et"], a["xt"], a["d"], a["g"], a["net"], a["mid"],
                  a["spr"], a["why"], a["day"])


def run(tk: Ticks, sig, ex: Execution) -> Trades:
    return simulate(tk, sig.idx, sig.direction, sig.rules, ex, sig.exit_long, sig.exit_short,
                    sig.sl_ticks, sig.tp_ticks, getattr(sig, "entry_px", None))
