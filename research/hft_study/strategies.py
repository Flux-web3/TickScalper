"""Candidate signal generators. All features are causal: the value at quote i
uses quotes <= i only. Signals fire on quote i; the simulator adds latency.
"""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np
from numpy.lib.stride_tricks import sliding_window_view

from .data import TRADE_TICK, Ticks
from .sim import ExitRules

# EA defaults (DualStrategyDemoEA.mq5 INTERNAL section / inputs, v1.1.0)
EA_STOP_TICKS = {"EURUSD": 10.0, "XAUUSD": 100.0}


@dataclass
class Signals:
    idx: np.ndarray
    direction: np.ndarray
    rules: ExitRules
    exit_long: np.ndarray | None = None
    exit_short: np.ndarray | None = None
    sl_ticks: np.ndarray | None = None   # optional per-signal overrides
    tp_ticks: np.ndarray | None = None


# ---------------------------------------------------------------- features
def nchange_features(tk: Ticks, n: int):
    """Mirror of FeatureEngine.Calculate over the last n quote changes."""
    tick = TRADE_TICK[tk.symbol]
    mid = tk.mid
    dm = np.diff(mid, prepend=mid[0])
    absc = np.cumsum(np.abs(dm))
    disp = np.full(len(mid), np.nan); pers = np.full(len(mid), np.nan)
    elapsed = np.full(len(mid), np.inf); gap = np.full(len(mid), np.inf)
    disp[n:] = mid[n:] - mid[:-n]
    sabs = absc[n:] - absc[:-n]
    with np.errstate(divide="ignore", invalid="ignore"):
        pers[n:] = np.where(sabs > 0, np.minimum(1.0, np.abs(disp[n:]) / sabs), 0.0)
    elapsed[n:] = tk.t[n:] - tk.t[:-n]
    gaps = np.diff(tk.t, prepend=tk.t[0])
    if len(gaps) >= n:
        gap[n - 1:] = sliding_window_view(gaps, n).max(axis=1)
    gap[:n] = np.inf
    disp_t = np.round(disp / tick, 6)
    with np.errstate(divide="ignore", invalid="ignore"):
        vel = disp_t / (elapsed / 1000.0)
    spread_t = (tk.ask - tk.bid) / tick
    # A window must not straddle two sessions/days.
    sameday = np.zeros(len(mid), bool); sameday[n:] = tk.day[n:] == tk.day[:-n]
    disp_t[~sameday] = np.nan
    return disp_t, pers, vel, elapsed, gap, spread_t


_MEMO: dict = {}


def _memo(key, fn):
    # Keyed on array identity; holds a reference to the arrays' owner via the
    # value only, so callers must keep their Ticks alive (they do in run_study).
    if key not in _MEMO:
        _MEMO[key] = fn()
    return _MEMO[key]


def clear_cache():
    _MEMO.clear()


def window_move(tk: Ticks, w_ms: int) -> np.ndarray:
    return _memo(("wm", id(tk.bid), id(tk.ask), id(tk.t), w_ms), lambda: _window_move(tk, w_ms))


def rolling_sigma(tk: Ticks, w_ms: int, lookback_ms: int = 600_000, grid_ms: int = 100) -> np.ndarray:
    return _memo(("rs", id(tk.bid), id(tk.ask), id(tk.t), w_ms, lookback_ms, grid_ms),
                 lambda: _rolling_sigma(tk, w_ms, lookback_ms, grid_ms))


def _window_move(tk: Ticks, w_ms: int) -> np.ndarray:
    """Mid move (trade ticks) from the last quote at or before t-w to now."""
    tick = TRADE_TICK[tk.symbol]
    mid = tk.mid
    j = np.searchsorted(tk.t, tk.t - w_ms, side="right") - 1
    ok = (j >= 0)
    out = np.full(len(mid), np.nan)
    jj = np.clip(j, 0, None)
    out[ok] = (mid[ok] - mid[jj[ok]]) / tick
    out[tk.day != tk.day[jj]] = np.nan
    return out


def _rolling_sigma(tk: Ticks, w_ms: int, lookback_ms: int = 600_000, grid_ms: int = 100) -> np.ndarray:
    """Causal RMS of w-ms mid moves over the previous lookback_ms, sampled on a
    grid, per day. Value at quote i uses grid points strictly before t_i."""
    tick = TRADE_TICK[tk.symbol]
    out = np.full(len(tk.t), np.nan)
    for d in np.unique(tk.day):
        m = np.flatnonzero(tk.day == d)
        t = tk.t[m]; mid = tk.mid[m]
        g = np.arange(t[0], t[-1] + grid_ms, grid_ms)
        gi = np.searchsorted(t, g, side="right") - 1
        gm = mid[np.clip(gi, 0, None)]
        lag = w_ms // grid_ms
        r = np.zeros(len(g)); r[lag:] = (gm[lag:] - gm[:-lag]) / tick
        r2 = np.cumsum(r * r)
        L = lookback_ms // grid_ms
        ms = np.full(len(g), np.nan)
        ms[L + lag:] = (r2[L + lag:] - r2[lag:-L]) / L if L > 0 else np.nan
        sig = np.sqrt(ms)
        # strictly previous grid point for causality
        k = np.searchsorted(g, t, side="left") - 1
        val = np.where(k >= 0, sig[np.clip(k, 0, None)], np.nan)
        out[m] = val
    return out


def crossing(cond: np.ndarray) -> np.ndarray:
    """True on the first quote of each run where cond becomes true."""
    c = np.asarray(cond, bool)
    return c & ~np.r_[False, c[:-1]]


# ---------------------------------------------------------------- existing STR1
def s1_existing(tk: Ticks, lookback=12, disp=4.0, pers=0.72, vel=4.0, max_spread=12.0,
                max_gap=500, horizon=3000, reversal=True, max_hold_ms=60_000,
                trail=(12.0, 8.0), stop=None) -> Signals:
    d, p, v, el, g, sp = nchange_features(tk, lookback)
    ok = (np.abs(d) >= disp) & (p >= pers) & (np.abs(v) >= vel) & (sp <= max_spread) \
        & (g <= max_gap) & (el <= horizon)
    ok &= np.isfinite(d)
    idx = np.flatnonzero(ok)
    direction = np.sign(d[idx]).astype(int)
    stop = EA_STOP_TICKS[tk.symbol] if stop is None else stop
    rules = ExitRules(sl_ticks=stop, trail_start_ticks=trail[0], trail_dist_ticks=trail[1],
                      max_hold_ms=max_hold_ms)
    el_flag = es_flag = None
    if reversal:
        rd, rp, rv, rel, rg, rsp = nchange_features(tk, 6)
        q = (rp >= 0.65) & (np.abs(rv) >= 2.0) & (rsp <= 20) & (rg <= 500) & (rel <= 2000)
        opp_long = ok & (d < 0); opp_short = ok & (d > 0)   # opposite STR1 signal
        el_flag = (q & (rd <= -4.0)) | opp_long
        es_flag = (q & (rd >= 4.0)) | opp_short
    return Signals(idx, direction, rules, el_flag, es_flag)


# ---------------------------------------------------------------- pullback machine (STR2 and variants)
def pullback_machine(tk: Ticks, impulse_dir: np.ndarray, min_pb: np.ndarray, max_pb: np.ndarray,
                     resume: np.ndarray, quality: np.ndarray, setup_age_ms: int):
    """Faithful port of EvaluateSTR02's state machine (thresholds in trade
    ticks, possibly per-quote arrays fixed at arming time)."""
    tick = TRADE_TICK[tk.symbol]
    # Prices lie on the tick grid; round so a 2-tick move is exactly 2.0
    # (raw double division yields 1.9999999 and silently misses thresholds).
    mid = np.round(tk.mid / tick, 6)
    t = tk.t
    n = len(t)
    arm = np.flatnonzero(impulse_dir != 0)
    sig_i, sig_d = [], []
    i_ptr = 0
    pos = 0
    while i_ptr < len(arm):
        i = arm[i_ptr]
        if i < pos:
            i_ptr += 1; continue
        if not quality[i]:
            i_ptr += 1; continue
        d = impulse_dir[i]; start = t[i]
        mn, mx, rs = min_pb[i], max_pb[i], resume[i]
        ext = mid[i]; pb_ext = mid[i]; seen = False
        j = i + 1; fired = False
        while j < n:
            if not quality[j]:
                j += 1; continue  # EA returns early on a quality gate, setup kept
            if t[j] - start > setup_age_ms or t[j] < start:
                break
            m = mid[j]
            if d > 0:
                if not seen:
                    if m > ext: ext = m
                    adv = ext - m
                    if adv > mx: break
                    if adv >= mn: seen = True; pb_ext = m
                    else: j += 1; continue
                if m < pb_ext: pb_ext = m
                adv = ext - pb_ext; fav = m - pb_ext
            else:
                if not seen:
                    if m < ext: ext = m
                    adv = m - ext
                    if adv > mx: break
                    if adv >= mn: seen = True; pb_ext = m
                    else: j += 1; continue
                if m > pb_ext: pb_ext = m
                adv = pb_ext - ext; fav = pb_ext - m
            if adv > mx:
                break
            if fav >= rs:
                sig_i.append(j); sig_d.append(d); fired = True
                break
            j += 1
        pos = j + 1
        i_ptr += 1
    return np.asarray(sig_i, int), np.asarray(sig_d, int)


def s2_existing(tk: Ticks, lookback=12, impulse=6.0, pers=0.70, vel=3.0, max_spread=12.0,
                max_gap=500, horizon=3000, min_pb=2.0, max_pb=8.0, resume=2.0,
                setup_age=3000, max_hold_ms=60_000, trail=(12.0, 8.0), stop=None,
                reversal=True) -> Signals:
    d, p, v, el, g, sp = nchange_features(tk, lookback)
    quality = (sp <= max_spread) & (g <= max_gap) & (el <= horizon) & np.isfinite(d)
    imp = quality & (np.abs(d) >= impulse) & (p >= pers) & (np.abs(v) >= vel)
    imp_dir = np.where(imp, np.sign(d), 0).astype(int)
    n = len(d)
    idx, direction = pullback_machine(tk, imp_dir, np.full(n, min_pb), np.full(n, max_pb),
                                      np.full(n, resume), quality, setup_age)
    stop = EA_STOP_TICKS[tk.symbol] if stop is None else stop
    rules = ExitRules(sl_ticks=stop, trail_start_ticks=trail[0], trail_dist_ticks=trail[1],
                      max_hold_ms=max_hold_ms)
    el_flag = es_flag = None
    if reversal:
        rd, rp, rv, rel, rg, rsp = nchange_features(tk, 6)
        q = (rp >= 0.65) & (np.abs(rv) >= 2.0) & (rsp <= 20) & (rg <= 500) & (rel <= 2000)
        el_flag = q & (rd <= -4.0); es_flag = q & (rd >= 4.0)
    return Signals(idx, direction, rules, el_flag, es_flag)


# ---------------------------------------------------------------- volatility-normalised families
def vol_trigger(tk: Ticks, w_ms: int, k: float, spread_cap: float):
    mv = window_move(tk, w_ms)
    sig = rolling_sigma(tk, w_ms)
    spread_t = (tk.ask - tk.bid) / TRADE_TICK[tk.symbol]
    z = mv / sig
    cond = np.isfinite(z) & (np.abs(z) >= k) & (spread_t <= spread_cap) & (sig > 0)
    first = crossing(cond)
    idx = np.flatnonzero(first)
    return idx, np.sign(mv[idx]).astype(int), sig, mv


def mom_vol(tk: Ticks, w_ms: int, k: float, hold_ms: int, tp_sig: float, sl_sig: float,
            spread_cap: float, fade: bool = False, min_stop_ticks: float = 3.0) -> Signals:
    idx, dirn, sig, _ = vol_trigger(tk, w_ms, k, spread_cap)
    if fade:
        dirn = -dirn
    s = sig[idx]
    sl = np.maximum(sl_sig * s, min_stop_ticks)
    tp = np.maximum(tp_sig * s, 1.0)
    rules = ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=hold_ms)
    return Signals(idx, dirn, rules, None, None, sl, tp)


def leadlag(target: Ticks, source: Ticks, w_ms: int, k: float, hold_ms: int, tp_sig: float,
            sl_sig: float, spread_cap: float, sign: int, min_stop_ticks: float = 3.0) -> Signals:
    """A k-sigma move in `source` over w_ms triggers a trade in `target` with
    direction sign * sign(source move). EURUSD up = USD down -> XAUUSD up (sign +1)."""
    s_idx, s_dir, _, _ = vol_trigger(source, w_ms, k, np.inf)
    s_t = source.t[s_idx]
    # first target quote at/after the source trigger (conservative timing)
    j = np.searchsorted(target.t, s_t, side="left")
    ok = j < len(target.t)
    j, d = j[ok], (sign * s_dir[ok])
    tsig = rolling_sigma(target, w_ms)
    spread_t = (target.ask - target.bid) / TRADE_TICK[target.symbol]
    keep = np.isfinite(tsig[j]) & (tsig[j] > 0) & (spread_t[j] <= spread_cap) & \
        (np.abs(target.t[j] - s_t[ok]) <= 1000)
    j, d = j[keep], d[keep]
    s = tsig[j]
    rules = ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=hold_ms)
    return Signals(j, d.astype(int), rules, None, None, np.maximum(sl_sig * s, min_stop_ticks),
                   np.maximum(tp_sig * s, 1.0))


def pullback_vol(tk: Ticks, w_ms: int, k: float, pb_lo: float, pb_hi: float, res: float,
                 setup_age: int, hold_ms: int, tp_sig: float, sl_sig: float,
                 spread_cap: float, min_stop_ticks: float = 3.0) -> Signals:
    mv = window_move(tk, w_ms)
    sig = rolling_sigma(tk, w_ms)
    spread_t = (tk.ask - tk.bid) / TRADE_TICK[tk.symbol]
    quality = np.isfinite(sig) & (sig > 0) & (spread_t <= spread_cap)
    z = np.where(quality, mv / np.where(sig > 0, sig, np.nan), 0)
    imp = crossing(np.abs(z) >= k) & quality
    imp_dir = np.where(imp, np.sign(mv), 0).astype(int)
    a = np.abs(np.nan_to_num(mv))
    idx, dirn = pullback_machine(tk, imp_dir, pb_lo * a, pb_hi * a, res * a, quality, setup_age)
    s = sig[idx]
    rules = ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=hold_ms)
    return Signals(idx, dirn, rules, None, None, np.maximum(sl_sig * s, min_stop_ticks),
                   np.maximum(tp_sig * s, 1.0))


# ---------------------------------------------------------------- declared grids (pre-registered)
GRID = {
    "MOM_VOL": [dict(w_ms=w, k=k, hold_ms=h, tp_sig=tp, sl_sig=sl)
                for w in (500, 1000, 2000) for k in (2.5, 3.5, 5.0) for h in (5_000, 10_000, 30_000)
                for tp, sl in ((1.0, 1.0), (2.0, 1.0), (1.5, 1.5))],
    "MR_VOL": [dict(w_ms=w, k=k, hold_ms=h, tp_sig=tp, sl_sig=sl, fade=True)
               for w in (500, 1000, 2000) for k in (2.5, 3.5, 5.0) for h in (5_000, 10_000, 30_000)
               for tp, sl in ((1.0, 1.0), (0.5, 1.0), (1.0, 2.0))],
    "LEADLAG": [dict(w_ms=w, k=k, hold_ms=h, tp_sig=tp, sl_sig=sl)
                for w in (250, 500, 1000) for k in (3.0, 4.0, 5.0) for h in (2_000, 5_000, 10_000)
                for tp, sl in ((1.0, 1.0), (2.0, 1.0))],
    "PULLBACK_VOL": [dict(w_ms=w, k=k, pb_lo=lo, pb_hi=hi, res=r, setup_age=a, hold_ms=h,
                          tp_sig=tp, sl_sig=sl)
                     for w in (1000, 2000) for k in (2.5, 3.5) for lo, hi in ((0.2, 0.5), (0.3, 0.7))
                     for r in (0.2, 0.4) for a in (3000,) for h in (10_000, 30_000)
                     for tp, sl in ((1.0, 1.0), (2.0, 1.0))],
}
