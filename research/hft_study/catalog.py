"""TickScalper catalogue families added by pre-registration amendment A1:
STR-03, STR-04 (normalised, PR #23 port), STR-05, STR-06, STR-13 (diagnostic)
and STR-16 (WayGrowLite v1.2 public reference). See PREREGISTRATION.md A1 and
docs/STRATEGY_REGISTER_2026-12.md.

All features are causal: a decision at quote i uses quotes <= i only. Hot
loops use numba when it is installed; results are identical without it.
"""
from __future__ import annotations

from dataclasses import dataclass

import numpy as np

from .data import TRADE_TICK, Ticks
from .sim import Execution, ExitRules, Trades, simulate

try:  # optional accelerator
    from numba import njit
except Exception:  # pragma: no cover - fallback keeps results identical
    def njit(*a, **k):
        if a and callable(a[0]):
            return a[0]
        return lambda f: f

SCALE = {"EURUSD": 1.0, "XAUUSD": 10.0}   # trade-tick threshold scale (EA stops 10 / 100)
COMMISSION_TICKS = 6.0


@dataclass
class CatSignals:
    idx: np.ndarray
    direction: np.ndarray
    rules: ExitRules
    exit_long: np.ndarray | None = None
    exit_short: np.ndarray | None = None
    sl_ticks: np.ndarray | None = None
    tp_ticks: np.ndarray | None = None
    entry_px: np.ndarray | None = None


def _ticks_mid(tk: Ticks) -> np.ndarray:
    return np.round(tk.mid / TRADE_TICK[tk.symbol], 6)


def _spread_ticks(tk: Ticks) -> np.ndarray:
    return np.round((tk.ask - tk.bid) / TRADE_TICK[tk.symbol], 6)


# ------------------------------------------------------------------ STR-03
@njit(cache=True)
def _prev_window_range(t, m, day, w_ms):
    """max/min of m over quotes in [t_i - w, t_i) of the same day (excl. i)."""
    n = len(t)
    hi = np.full(n, np.nan); lo = np.full(n, np.nan); full = np.zeros(n, np.bool_)
    qmax = np.empty(n, np.int64); qmin = np.empty(n, np.int64)
    hmax = 0; tmax = 0; hmin = 0; tmin = 0
    left = 0
    for i in range(n):
        # window [t_i - w, t_i): add i-1, drop < t_i - w or other day
        if i > 0 and day[i - 1] == day[i]:
            j = i - 1
            while tmax > hmax and m[qmax[tmax - 1]] <= m[j]:
                tmax -= 1
            qmax[tmax] = j; tmax += 1
            while tmin > hmin and m[qmin[tmin - 1]] >= m[j]:
                tmin -= 1
            qmin[tmin] = j; tmin += 1
        else:
            hmax = tmax = hmin = tmin = 0
            left = i
        while hmax < tmax and (t[qmax[hmax]] < t[i] - w_ms or day[qmax[hmax]] != day[i]):
            hmax += 1
        while hmin < tmin and (t[qmin[hmin]] < t[i] - w_ms or day[qmin[hmin]] != day[i]):
            hmin += 1
        if hmax < tmax:
            hi[i] = m[qmax[hmax]]; lo[i] = m[qmin[hmin]]
        full[i] = t[i] - t[left] >= w_ms
    return hi, lo, full


def str03_breakout(tk: Ticks, sigma: np.ndarray, wc_ms: int, c: float, b: float, hold_ms: int,
                   tp_sig: float, sl_sig: float, spread_cap: float) -> CatSignals:
    m = _ticks_mid(tk)
    hi, lo, full = _prev_window_range(tk.t, m, tk.day, wc_ms)
    rng = hi - lo
    sp = _spread_ticks(tk)
    ok = full & np.isfinite(rng) & np.isfinite(sigma) & (sigma > 0) & (sp <= spread_cap)
    compressed = ok & (rng <= c * sigma)
    up = compressed & (m >= hi + b * sigma)
    dn = compressed & (m <= lo - b * sigma)
    sig = up | dn
    first = sig & ~np.r_[False, sig[:-1]]
    idx = np.flatnonzero(first)
    d = np.where(up[idx], 1, -1)
    s = sigma[idx]
    return CatSignals(idx, d, ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=hold_ms),
                      sl_ticks=np.maximum(sl_sig * s, 3.0), tp_ticks=np.maximum(tp_sig * s, 1.0))


# ------------------------------------------------------------------ STR-04 (PR #23 evaluate_str03 port)
@njit(cache=True)
def _str04_scan(t, m, sp, day, L, min_disp, min_pers, min_pbq, max_pbq, fr_lo, fr_hi, buf,
                max_age, max_sp, max_gap):
    """Port of tickscalper_research.str03.evaluate_str03 on tick-unit mids
    (trade_tick_size = 1 after rounding, epsilon 1e-6)."""
    n = len(t)
    eps = 1e-6
    out_i = []; out_d = []
    used = np.zeros(n, np.bool_)   # emitted pivots
    for cur in range(L + min_pbq + 1, n):
        first_p = max(L, cur - max_pbq - 1)
        last_p = cur - min_pbq - 1
        for p in range(last_p, first_p - 1, -1):
            if used[p]:
                continue
            cnt = cur - p - 1
            if cnt < min_pbq or cnt > max_pbq:
                continue
            if t[cur] - t[p] > max_age:
                continue
            s0 = p - L
            if day[s0] != day[cur]:
                continue
            path = 0.0
            for k in range(s0 + 1, p + 1):
                path += abs(m[k] - m[k - 1])
            if path <= eps:
                continue
            disp = m[p] - m[s0]
            pers = abs(disp) / path
            if abs(disp) < min_disp:
                continue
            if pers + 1e-12 < min_pers:
                continue
            msp = 0.0; mgap = 0
            for k in range(s0, cur + 1):
                if sp[k] > msp:
                    msp = sp[k]
                if k > s0 and t[k] - t[k - 1] > mgap:
                    mgap = t[k] - t[k - 1]
            if msp > max_sp or mgap > max_gap:
                continue
            pm = m[p]
            bad = False
            if disp > 0:
                for k in range(s0, p):
                    if m[k] > pm + eps:
                        bad = True; break
                if bad:
                    continue
                mn = 1e300
                for k in range(p + 1, cur):
                    if m[k] > pm + eps:
                        bad = True; break
                    if m[k] < mn:
                        mn = m[k]
                if bad:
                    continue
                depth = pm - mn
                conf = m[cur] >= pm + buf - eps
                dirn = 1
            else:
                for k in range(s0, p):
                    if m[k] < pm - eps:
                        bad = True; break
                if bad:
                    continue
                mx = -1e300
                for k in range(p + 1, cur):
                    if m[k] < pm - eps:
                        bad = True; break
                    if m[k] > mx:
                        mx = m[k]
                if bad:
                    continue
                depth = mx - pm
                conf = m[cur] <= pm - buf + eps
                dirn = -1
            if not conf or depth <= 0:
                continue
            frac = depth / abs(disp)
            if not (fr_lo - 1e-12 <= frac <= fr_hi + 1e-12):
                continue
            out_i.append(cur); out_d.append(dirn)
            used[p] = True
            break
    return np.array(out_i, np.int64), np.array(out_d, np.int64)


def str04_norm(tk: Ticks, sigma: np.ndarray, lookback: int, min_disp: float, fr: tuple,
               exits: str, spread_cap: float, min_pers: float = 0.6, min_pbq: int = 1,
               max_pbq: int = 6, buf: float = 1.0, max_age: int = 3000, max_gap: int = 500) -> CatSignals:
    s = SCALE[tk.symbol]
    m = _ticks_mid(tk); sp = _spread_ticks(tk)
    idx, d = _str04_scan(tk.t, m, sp, tk.day, lookback, min_disp * s, min_pers, min_pbq, max_pbq,
                         fr[0], fr[1], buf * s, max_age, spread_cap, max_gap)
    if exits == "EA":
        return CatSignals(idx, d, ExitRules(sl_ticks=10.0 * s, trail_start_ticks=12.0 * s,
                                            trail_dist_ticks=8.0 * s, max_hold_ms=60_000))
    sg = sigma[idx]
    keep = np.isfinite(sg) & (sg > 0)
    idx, d, sg = idx[keep], d[keep], sg[keep]
    return CatSignals(idx, d, ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=30_000),
                      sl_ticks=np.maximum(sg, 3.0), tp_ticks=np.maximum(sg, 1.0))


# ------------------------------------------------------------------ STR-05
@njit(cache=True)
def _str05_scan(t, m, day, shock, shock_dir, shock_size, wait_ms, retrace):
    n = len(t)
    out_i = []; out_d = []; out_sl = []; out_sz = []
    i = 0
    while i < n:
        if shock[i]:
            d = shock_dir[i]; size = shock_size[i]
            ext = m[i]
            j = i + 1
            fired = False
            while j < n and day[j] == day[i] and t[j] - t[i] <= wait_ms:
                if d > 0:
                    if m[j] > ext:
                        ext = m[j]
                    if ext - m[j] >= retrace * size:
                        fired = True; break
                else:
                    if m[j] < ext:
                        ext = m[j]
                    if m[j] - ext >= retrace * size:
                        fired = True; break
                j += 1
            if fired:
                out_i.append(j); out_d.append(-d)
                out_sl.append(abs(ext - m[j]) + 0.25 * size); out_sz.append(size)
                i = j + 1
                continue
            i = j
            continue
        i += 1
    return (np.array(out_i, np.int64), np.array(out_d, np.int64),
            np.array(out_sl, np.float64), np.array(out_sz, np.float64))


def str05_snap(tk: Ticks, move_w: np.ndarray, sig_w: np.ndarray, move_60_prior: np.ndarray,
               sig_60: np.ndarray, k: float, f: float, hold_ms: int, spread_cap: float,
               wait_ms: int = 2000, retrace: float = 0.2) -> CatSignals:
    sp = _spread_ticks(tk)
    z = move_w / sig_w
    calm = np.abs(move_60_prior) < 3.0 * sig_60
    ok = np.isfinite(z) & (sig_w > 0) & np.isfinite(move_60_prior) & np.isfinite(sig_60) & calm & (sp <= spread_cap)
    cond = ok & (np.abs(z) >= k)
    first = cond & ~np.r_[False, cond[:-1]]
    m = _ticks_mid(tk)
    idx, d, sl, size = _str05_scan(tk.t, m, tk.day, first, np.sign(move_w).astype(np.int64),
                                   np.abs(np.nan_to_num(move_w)), wait_ms, retrace)
    keep = sp[idx] <= spread_cap if len(idx) else np.zeros(0, bool)
    idx, d, sl, size = idx[keep], d[keep], sl[keep], size[keep]
    return CatSignals(idx, d, ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=hold_ms),
                      sl_ticks=np.maximum(sl, 3.0), tp_ticks=np.maximum(f * size, 1.0))


# ------------------------------------------------------------------ STR-06
def str06_imbalance(tk: Ticks, sigma: np.ndarray, N: int, theta: float, hold_ms: int,
                    tp_sig: float, sl_sig: float, spread_cap: float) -> CatSignals:
    m = _ticks_mid(tk)
    dm = np.diff(m, prepend=m[0])
    sgn = np.sign(dm)
    c = np.cumsum(sgn)
    imb = np.full(len(m), np.nan)
    imb[N:] = (c[N:] - c[:-N]) / N
    same = np.zeros(len(m), bool); same[N:] = tk.day[N:] == tk.day[:-N]
    sp = _spread_ticks(tk)
    cond = same & np.isfinite(imb) & (np.abs(imb) >= theta) & np.isfinite(sigma) & (sigma > 0) & (sp <= spread_cap)
    first = cond & ~np.r_[False, cond[:-1]]
    idx = np.flatnonzero(first)
    d = np.sign(imb[idx]).astype(int)
    s = sigma[idx]
    return CatSignals(idx, d, ExitRules(sl_ticks=1.0, tp_ticks=1.0, max_hold_ms=hold_ms),
                      sl_ticks=np.maximum(sl_sig * s, 3.0), tp_ticks=np.maximum(tp_sig * s, 1.0))


# ------------------------------------------------------------------ STR-16 (WayGrowLite v1.2 public reference)
def m1_envelope(tk: Ticks, period: int, dev: float):
    """Bid-based M1 bars including the forming bar (MT4 shift 0). Lower band =
    SMA(period, bar HIGH)*(1-dev/100); upper band = SMA(period, bar LOW)*(1+dev/100).
    Requires period-1 completed bars of the same day."""
    t, bid = tk.t, tk.bid
    minute = t // 60_000
    n = len(t)
    new_bar = np.r_[True, (minute[1:] != minute[:-1]) | (tk.day[1:] != tk.day[:-1])]
    bar_id = np.cumsum(new_bar) - 1
    nb = bar_id[-1] + 1 if n else 0
    # forming high/low so far within the bar
    fh = np.empty(n); fl = np.empty(n)
    starts = np.flatnonzero(new_bar)
    ends = np.r_[starts[1:], n]
    bar_hi = np.empty(nb); bar_lo = np.empty(nb); bar_day = tk.day[starts]
    for b, (a, e) in enumerate(zip(starts, ends)):
        seg = bid[a:e]
        fh[a:e] = np.maximum.accumulate(seg); fl[a:e] = np.minimum.accumulate(seg)
        bar_hi[b] = seg.max(); bar_lo[b] = seg.min()
    k = period - 1
    ch = np.cumsum(np.r_[0.0, bar_hi]); cl = np.cumsum(np.r_[0.0, bar_lo])
    prev_hi_sum = np.full(nb, np.nan); prev_lo_sum = np.full(nb, np.nan)
    for b in range(k, nb):
        if bar_day[b - k] == bar_day[b]:
            prev_hi_sum[b] = ch[b] - ch[b - k]; prev_lo_sum[b] = cl[b] - cl[b - k]
    sma_h = (prev_hi_sum[bar_id] + fh) / period
    sma_l = (prev_lo_sum[bar_id] + fl) / period
    lower = sma_h * (1 - dev / 100.0)
    upper = sma_l * (1 + dev / 100.0)
    return lower, upper, fh - fl


@njit(cache=True)
def _str16_pending(start, t, bid, ask, day, setup, gate, limit_px, lag, hard, expiry_ms, cap_px,
                   hist_t, hist_l, allowed):
    """From quote `start` (strategy flat), place a pending stop on the first
    eligible setup quote and follow it until trigger/cancel. Returns
    (status, trigger_idx, dir, fill_px, order_level, next_start).
    status 1 = triggered, 0 = no more setups, 2 = cancelled (resume at next_start).
    `allowed` (amendment A4 session gating): orders are only placed on allowed
    quotes, and the EA cancels a resting order on the first quote outside the
    allowed set (the cancel reaches the server `lag` ms later)."""
    n = len(t)
    i = start
    while i < n:
        if setup[i] != 0 and gate[i] and allowed[i]:
            break
        i += 1
    if i >= n:
        return 0, -1, 0, 0.0, 0.0, n
    d = setup[i]
    desired = ask[i] + limit_px if d > 0 else bid[i] - limit_px
    # desired-level history: (time computed, level); server uses the latest one
    # computed at least `lag` ms before the quote being tested.
    hist_t[0] = t[i]; hist_l[0] = desired; h = 1
    ptr = -1
    cancel_t = -1
    j = i + 1
    while j < n and day[j] == day[i]:
        # server-side level in force at quote j
        while ptr + 1 < h and hist_t[ptr + 1] <= t[j] - lag:
            ptr += 1
        if cancel_t >= 0 and t[j] >= cancel_t + lag:
            return 2, -1, 0, 0.0, 0.0, j
        if ptr >= 0:
            lvl = hist_l[ptr]
            if d > 0 and ask[j] >= lvl:
                return 1, j, d, ask[j], lvl, j + 1
            if d < 0 and bid[j] <= lvl:
                return 1, j, d, bid[j], lvl, j + 1
        # EA side on quote j: trail the pending order (only toward price)
        if cancel_t < 0:
            if (hard and (t[j] - t[i] > expiry_ms or ask[j] - bid[j] > cap_px)) or not allowed[j]:
                cancel_t = t[j]
            else:
                nd = ask[j] + limit_px if d > 0 else bid[j] - limit_px
                if (d > 0 and nd < desired) or (d < 0 and nd > desired):
                    desired = nd
                    hist_t[h] = t[j]; hist_l[h] = desired; h += 1
        j += 1
    return 2, -1, 0, 0.0, 0.0, j   # day ended: order cancelled (no overnight data)


def lwma_bands(tk: Ticks, period: int, tf_min: int = 1):
    """MT4 iMA(MODE_LWMA, shift 0) of bid-based bar LOW (lower band) and HIGH (upper
    band) on tf_min-minute bars, including the forming bar (weight `period`; the
    bar k back has weight period-k). Requires period-1 completed bars of the same day.
    Returns (lower, upper, forming_range)."""
    t, bid = tk.t, tk.bid
    n = len(t)
    b_ix = t // (tf_min * 60_000)
    new_bar = np.r_[True, (b_ix[1:] != b_ix[:-1]) | (tk.day[1:] != tk.day[:-1])]
    bar_id = np.cumsum(new_bar) - 1
    starts = np.flatnonzero(new_bar); ends = np.r_[starts[1:], n]
    nb = len(starts)
    fh = np.empty(n); fl = np.empty(n)
    bar_hi = np.empty(nb); bar_lo = np.empty(nb); bar_day = tk.day[starts]
    for b, (a, e) in enumerate(zip(starts, ends)):
        seg = bid[a:e]
        fh[a:e] = np.maximum.accumulate(seg); fl[a:e] = np.minimum.accumulate(seg)
        bar_hi[b] = seg.max(); bar_lo[b] = seg.min()
    wsum = period * (period + 1) / 2.0
    ph = np.full(nb, np.nan); pl = np.full(nb, np.nan)   # weighted sum of the period-1 completed bars
    for b in range(period - 1, nb):
        if bar_day[b - (period - 1)] != bar_day[b]:
            continue
        sh = sl_ = 0.0
        for k in range(1, period):
            w = period - k
            sh += w * bar_hi[b - k]; sl_ += w * bar_lo[b - k]
        ph[b] = sh; pl[b] = sl_
    lower = (pl[bar_id] + period * fl) / wsum
    upper = (ph[bar_id] + period * fh) / wsum
    return lower, upper, fh - fl


def str16_setup(tk: Ticks, filt: float, gate: float | None, dev: float, period: int = 5,
                bands: str = "ENV", tf_min: int = 1):
    """Per-quote STR-16 setup direction (+1 buy stop, -1 sell stop), spread-gate
    flag and the bands (lower, upper). Mirrored exactly by the MQL5 module
    TSM_Str16.mqh (tests/test_mql5_equivalence.py)."""
    tick = TRADE_TICK[tk.symbol]
    if bands == "ENV":
        lower, upper, rng = m1_envelope(tk, period, dev)
    else:
        lower, upper, rng = lwma_bands(tk, period, tf_min)
    ok = np.isfinite(lower) & np.isfinite(upper)
    setup = np.zeros(len(tk), np.int64)
    big = ok & (rng > filt * tick)
    setup[big & (tk.bid < lower)] = 1
    setup[big & ~(tk.bid < lower) & (tk.bid > upper)] = -1
    if gate is None:
        gate_ok = np.ones(len(tk), bool)
    else:
        spd = tk.ask - tk.bid
        c = np.cumsum(np.r_[0.0, spd])
        k = np.arange(len(spd)); lo = np.maximum(0, k - 29)
        avg = (c[k + 1] - c[lo]) / (k + 1 - lo)
        gate_ok = avg + COMMISSION_TICKS * tick <= gate * tick + 1e-12
    return setup, gate_ok, lower, upper


def run_str16(tk: Ticks, ex: Execution, filt: float, sl: float, limit: float, dist: float,
              gate: float | None, dev: float, mode: str, spread_cap: float,
              period: int = 5, bands: str = "ENV", tf_min: int = 1,
              allowed: np.ndarray | None = None) -> Trades:
    """bands='ENV': public v1.2 Envelope bands (SMA period, dev %) on M1.
    bands='LWMA': owner .set (HFT_2) hypothesis - LWMA(period) of bar LOW/HIGH on tf_min bars."""
    tick = TRADE_TICK[tk.symbol]
    setup, gate_ok, _, _ = str16_setup(tk, filt, gate, dev, period, bands, tf_min)
    hard = mode == "HARD"
    rules = ExitRules(sl_ticks=sl, trail_dist_ticks=dist, trail_always=True, trail_lag_ms=ex.latency_ms,
                      max_hold_ms=60_000 if hard else 1_800_000)
    parts = []
    start = 0
    n = len(tk)
    hist_t = np.empty(n, np.int64); hist_l = np.empty(n)
    allowed = np.ones(n, np.bool_) if allowed is None else np.asarray(allowed, np.bool_)
    while start < n:
        st, j, d, px, lvl, nxt = _str16_pending(start, tk.t, tk.bid, tk.ask, tk.day, setup, gate_ok,
                                                 limit * tick, ex.latency_ms, hard, 10_000,
                                                 spread_cap * tick, hist_t, hist_l, allowed)
        if st == 0:
            break
        if st == 2:
            start = nxt
            continue
        # initial SL is relative to the order level (price_24 -/+ StopLoss)
        sl_dist = sl + max(0.0, (px - lvl) * d) / tick
        tr = simulate(tk, np.array([j]), np.array([d]), rules, ex, sl_arr=np.array([sl_dist]),
                      entry_px=np.array([px]))
        if len(tr) == 0:
            start = nxt
            continue
        parts.append(tr)
        start = int(np.searchsorted(tk.t, tr.exit_t[0], side="right"))
    return _concat(tk.symbol, parts)


def _concat(sym, parts) -> Trades:
    if not parts:
        z = np.zeros(0)
        return Trades(sym, z, z, z, z, z, z, z, z, z, z)
    f = lambda a: np.concatenate([getattr(p, a) for p in parts])
    return Trades(sym, f("signal_t"), f("entry_t"), f("exit_t"), f("direction"), f("gross_ticks"),
                  f("net_ticks"), f("mid_ticks"), f("entry_spread_ticks"), f("exit_reason"), f("day"))


# ------------------------------------------------------------------ STR-13 diagnostic
def str13_tod(tk: Ticks, train_mask_day, slot_min: int = 30, tmin: float = 2.0, ex: Execution | None = None):
    """Train-estimated half-hour-slot direction; trade the slot in that sign
    (entry at the slot's first quote + latency at ask/bid, exit at slot end).
    Returns Trades over all days (caller splits train/test)."""
    ex = ex or Execution()
    tick = TRADE_TICK[tk.symbol]
    slot = (tk.t // (slot_min * 60_000))
    key = (tk.t // 60_000 % 1440) // slot_min   # slot of day (UTC)
    new = np.r_[True, slot[1:] != slot[:-1]]
    starts = np.flatnonzero(new); ends = np.r_[starts[1:], len(tk)] - 1
    mid = tk.mid
    ret = (mid[ends] - mid[starts]) / tick
    k = key[starts]
    tr_mask = np.isin(tk.day[starts], train_mask_day)
    sign = {}
    for s in np.unique(k):
        r = ret[tr_mask & (k == s)]
        if len(r) >= 5 and r.std(ddof=1) > 0:
            tstat = r.mean() / (r.std(ddof=1) / np.sqrt(len(r)))
            if abs(tstat) >= tmin:
                sign[int(s)] = int(np.sign(r.mean()))
    out = {x: [] for x in ("st", "et", "xt", "d", "g", "net", "mid", "spr", "why", "day")}
    for a, b, s in zip(starts, ends, k):
        d = sign.get(int(s), 0)
        if d == 0:
            continue
        e = int(np.searchsorted(tk.t, tk.t[a] + ex.latency_ms))
        if e >= b:
            continue
        entry = tk.ask[e] if d > 0 else tk.bid[e]
        px = tk.bid[b] if d > 0 else tk.ask[b]
        g = (px - entry) * d / tick
        out["st"].append(tk.t[a]); out["et"].append(tk.t[e]); out["xt"].append(tk.t[b]); out["d"].append(d)
        out["g"].append(g); out["net"].append(g - ex.commission_ticks)
        out["mid"].append((mid[b] - mid[e]) * d / tick); out["spr"].append((tk.ask[e] - tk.bid[e]) / tick)
        out["why"].append(2); out["day"].append(tk.day[e])
    a = {x: np.asarray(v) for x, v in out.items()}
    return Trades(tk.symbol, a["st"], a["et"], a["xt"], a["d"], a["g"], a["net"], a["mid"], a["spr"],
                  a["why"], a["day"]), sign


# ------------------------------------------------------------------ grids (amendment A1, fixed before results)
GRID = {
    "STR03_BRK": [dict(wc_ms=w, c=c, b=b, hold_ms=h, tp_sig=tp, sl_sig=sl)
                  for w in (30_000, 60_000) for c in (4.0, 6.0) for b in (0.5, 1.0)
                  for tp, sl in ((2.0, 1.0), (1.0, 1.0)) for h in (10_000, 30_000)],
    "STR04_NORM": [dict(lookback=L, min_disp=md, fr=fr, exits=ex)
                   for L in (12, 20) for md in (4.0, 8.0) for fr in ((0.2, 0.5), (0.3, 0.7))
                   for ex in ("EA", "SIGMA")],
    "STR05_SNAP": [dict(w=w, k=k, f=f, hold_ms=h)
                   for w in (1000, 2000) for k in (4.0, 6.0) for f in (0.5, 1.0) for h in (10_000, 30_000)],
    "STR06_IMB": [dict(N=N, theta=th, hold_ms=h, tp_sig=tp, sl_sig=sl)
                  for N in (20, 50) for th in (0.5, 0.7) for h in (5_000, 30_000)
                  for tp, sl in ((1.0, 1.0), (2.0, 1.0))],
    "STR16_ENV": [dict(filt=f, sl=s_, limit=l, dist=d, gate=g, dev=dev, mode=mode)
                  for (f, s_, l, d, g) in ((150, 60, 20, 30, 12), (15, 5, 2, 2, None), (50, 20, 5, 10, 12))
                  for dev in (0.02, 0.05) for mode in ("REF", "HARD")],
    # Amendment A2: owner-supplied .set for HFT_2.ex4 (MAPeriod=3, MAMethod=3=LWMA, Filter 15,
    # SL 5, Limit 2, Distance 2, spread gate 19000 = effectively off); timeframe unknown -> M1, M5.
    "STR16_MA": [dict(filt=15, sl=5, limit=2, dist=2, gate=None, dev=0.0, mode=mode, period=3,
                      bands="LWMA", tf_min=tf)
                 for tf in (1, 5) for mode in ("REF", "HARD")],
}
