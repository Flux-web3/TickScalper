"""Correctness tests for the amendment-A1 catalogue families (research/hft_study/catalog.py)
and the simulator options they use (server-side pending fill, always-on lagged trailing).
Synthetic data only; no market data needed."""
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from hft_study.data import Ticks  # noqa: E402
from hft_study.sim import Execution, ExitRules, simulate  # noqa: E402
from hft_study import catalog as C  # noqa: E402

TICK = 1e-5


def make(mids, step_ms=100, spread_ticks=2, day=20261006, t0=0):
    mids = np.asarray(mids, float) * TICK + 1.1
    t = t0 + np.arange(len(mids), dtype=np.int64) * step_ms
    half = spread_ticks * TICK / 2
    return Ticks("EURUSD", t, mids - half, mids + half, np.full(len(mids), day, np.int32))


class SimOptionTests(unittest.TestCase):
    def test_entry_px_is_server_fill_without_latency(self):
        tk = make([0, 0, 0, 20, 20])
        ex = Execution(latency_ms=150, commission_ticks=6, cooldown_ms=0)
        px = tk.ask[1]
        tr = simulate(tk, np.array([1]), np.array([1]), ExitRules(sl_ticks=50, tp_ticks=10, max_hold_ms=10_000),
                      ex, entry_px=np.array([px]))
        self.assertEqual(tr.entry_t[0], tk.t[1])                 # filled on the trigger quote
        self.assertAlmostEqual(tr.net_ticks[0], 10 - 6, places=6)

    def test_trail_always_respects_modify_latency(self):
        # long, entry at ask of q0 (= mid+1). fav: q1 -2, q2 +8, q3 +1 ...
        tk = make([0, 0, 10, 3, 3, 3])
        ex = Execution(latency_ms=0, commission_ticks=0, cooldown_ms=0)
        base = dict(sl_ticks=50, trail_dist_ticks=5, trail_always=True, max_hold_ms=10_000)
        no_lag = simulate(tk, np.array([0]), np.array([1]), ExitRules(**base), ex, entry_px=np.array([tk.ask[0]]))
        lag = simulate(tk, np.array([0]), np.array([1]), ExitRules(**base, trail_lag_ms=150), ex,
                       entry_px=np.array([tk.ask[0]]))
        self.assertEqual(no_lag.exit_t[0], 300)   # trail (8-5=3) known immediately
        self.assertEqual(lag.exit_t[0], 400)      # server learns of the q2 peak only at t >= 350
        self.assertEqual(lag.exit_reason[0], 0)

    def test_trail_always_trails_from_first_quote_without_threshold(self):
        tk = make([0, 0, 2, 2, -1, -1])
        ex = Execution(latency_ms=0, commission_ticks=0, cooldown_ms=0)
        r = ExitRules(sl_ticks=50, trail_dist_ticks=2, trail_always=True, max_hold_ms=10_000)
        tr = simulate(tk, np.array([0]), np.array([1]), r, ex, entry_px=np.array([tk.ask[0]]))
        # peak fav = 2-1-1 = 0 -> trail at -2; q4 fav = -1-1-1 = -3 <= -2 -> stop at q4
        self.assertEqual(tr.exit_t[0], 400)
        self.assertAlmostEqual(tr.net_ticks[0], -3, places=6)


class Str03Tests(unittest.TestCase):
    def test_breakout_window_excludes_current_quote(self):
        tk = make([0] * 20 + [5, 5])
        sigma = np.ones(len(tk))
        sig = C.str03_breakout(tk, sigma, wc_ms=1000, c=4.0, b=1.0, hold_ms=10_000, tp_sig=2, sl_sig=1,
                               spread_cap=12)
        self.assertEqual(list(sig.idx), [20])      # spike compared with the PRIOR window
        self.assertEqual(list(sig.direction), [1])

    def test_no_signal_before_window_is_full(self):
        tk = make([0, 0, 5, 5])
        sig = C.str03_breakout(tk, np.ones(len(tk)), wc_ms=1000, c=4.0, b=1.0, hold_ms=10_000, tp_sig=2,
                               sl_sig=1, spread_cap=12)
        self.assertEqual(len(sig.idx), 0)


class Str04Tests(unittest.TestCase):
    def test_impulse_pullback_breakout_buy(self):
        tk = make([0, 0, 0, 1, 2, 3, 4, 3, 2, 5, 5])
        sig = C.str04_norm(tk, np.ones(len(tk)), lookback=4, min_disp=4.0, fr=(0.2, 0.7), exits="EA",
                           spread_cap=12)
        self.assertEqual(list(sig.idx), [9])
        self.assertEqual(list(sig.direction), [1])

    def test_mirror_sell_and_too_deep_pullback_rejected(self):
        tk = make([0, 0, 0, -1, -2, -3, -4, -3, -2, -5])
        sig = C.str04_norm(tk, np.ones(len(tk)), 4, 4.0, (0.2, 0.7), "EA", 12)
        self.assertEqual((list(sig.idx), list(sig.direction)), ([9], [-1]))
        deep = make([0, 0, 0, 1, 2, 3, 4, 2, 0, 5])          # depth 4/4 = 1.0 > 0.7
        self.assertEqual(len(C.str04_norm(deep, np.ones(len(deep)), 4, 4.0, (0.2, 0.7), "EA", 12).idx), 0)

    def test_exact_threshold_counts_despite_float_noise(self):
        # 0.1+0.2 style noise: mids built from float prices must still give exact tick moves
        mids = np.array([0, 0, 0, 1, 2, 3, 4, 3, 2, 5], float)
        tk = make(mids)
        tk.bid[:] = tk.bid + 1e-17; tk.ask[:] = tk.ask - 1e-17
        sig = C.str04_norm(tk, np.ones(len(tk)), 4, 4.0, (0.2, 0.7), "EA", 12)
        self.assertEqual(list(sig.idx), [9])


class Str05Tests(unittest.TestCase):
    def test_shock_then_retrace_fades(self):
        m = [0, 0, 10, 12, 11, 9.5, 9]
        tk = make(m)
        n = len(tk)
        move = np.zeros(n); move[2] = 10.0
        sig = C.str05_snap(tk, move, np.ones(n), np.zeros(n), np.ones(n), k=4.0, f=0.5, hold_ms=10_000,
                           spread_cap=12)
        # extreme 12; retrace >= 0.2*10 = 2 first at mid 9.5 (index 5) -> SELL (fade the up-shock)
        self.assertEqual(list(sig.idx), [5])
        self.assertEqual(list(sig.direction), [-1])
        self.assertAlmostEqual(sig.tp_ticks[0], 5.0)

    def test_no_retrace_within_wait_no_trade(self):
        tk = make([0, 0, 10, 11, 12, 13])
        n = len(tk)
        move = np.zeros(n); move[2] = 10.0
        sig = C.str05_snap(tk, move, np.ones(n), np.zeros(n), np.ones(n), 4.0, 0.5, 10_000, 12)
        self.assertEqual(len(sig.idx), 0)


class Str06Tests(unittest.TestCase):
    def test_run_of_upticks_goes_long_once(self):
        tk = make([0, 0, 1, 2, 3, 4, 5, 6, 7])
        sig = C.str06_imbalance(tk, np.ones(len(tk)), N=5, theta=1.0, hold_ms=5_000, tp_sig=1, sl_sig=1,
                                spread_cap=12)
        self.assertEqual(list(sig.idx), [6])       # first quote whose last 5 changes are all up
        self.assertEqual(list(sig.direction), [1])


class Str16Tests(unittest.TestCase):
    def _pending(self, tk, lag, hard=False, expiry=10_000, allowed=None, setup_at=0):
        n = len(tk)
        setup = np.zeros(n, np.int64); setup[setup_at] = 1
        allowed = np.ones(n, np.bool_) if allowed is None else allowed
        return C._str16_pending(0, tk.t, tk.bid, tk.ask, tk.day, setup, np.ones(n, bool), 10 * TICK, lag,
                                hard, expiry, 1.0, np.empty(n, np.int64), np.empty(n), allowed)

    def test_no_order_placed_outside_session(self):
        tk = make([0, 20, 20])
        allowed = np.array([False, True, True])
        st, *_ = self._pending(tk, lag=150, allowed=allowed)
        self.assertEqual(st, 0)                              # the only setup quote is outside the session

    def test_resting_order_cancelled_when_session_ends(self):
        tk = make([0] * 10 + [30, 30, 30])                  # trigger move after the session has ended
        allowed = np.r_[np.ones(5, bool), np.zeros(8, bool)]
        st, j, d, px, lvl, nxt = self._pending(tk, lag=150, allowed=allowed)
        self.assertEqual(st, 2)                              # cancelled at q5 (t=500), effective t>=650
        self.assertEqual(tk.t[nxt], 700)

    def test_buy_stop_trails_down_and_server_level_lags(self):
        # ask: q0 A, q1 A-5 (EA trails order to A+5), q2..: A+6
        tk = make([0, -5, 6, 6, 6])
        A = tk.ask[0]
        st, j, d, px, lvl, _ = self._pending(tk, lag=150)
        self.assertEqual((st, j, d), (1, 3, 1))              # server sees A+5 only from t >= 250
        self.assertAlmostEqual(lvl, A + 5 * TICK, places=10)
        self.assertAlmostEqual(px, tk.ask[3], places=10)
        st0, j0, *_ = self._pending(tk, lag=0)
        self.assertEqual((st0, j0), (1, 2))

    def test_order_not_live_before_latency(self):
        tk = make([0, 20, 20])
        st, j, *_ = self._pending(tk, lag=150)
        self.assertEqual((st, j), (1, 2))                    # q1 (t=100) precedes server placement

    def test_hard_mode_cancels_after_expiry(self):
        tk = make([0] * 30)
        st, j, d, px, lvl, nxt = self._pending(tk, lag=150, hard=True, expiry=1000)
        self.assertEqual(st, 2)
        self.assertEqual(tk.t[nxt], 1100 + 200)              # cancel at t=1100, effective after latency

    def test_lwma_bands_mt4_weights_forming_bar(self):
        # M1 bars (bid): bar0 lo/hi 1.0/1.3, bar1 1.1/1.2, forming bar2 first quote 1.15
        t = np.array([0, 30_000, 60_000, 90_000, 120_000], np.int64)
        bid = np.array([1.0, 1.3, 1.1, 1.2, 1.15]); ask = bid + 2 * TICK
        tk = Ticks("EURUSD", t, bid, ask, np.full(5, 20261006, np.int32))
        lower, upper, rng = C.lwma_bands(tk, period=3, tf_min=1)
        self.assertTrue(np.isnan(lower[3]))
        self.assertAlmostEqual(lower[4], (3 * 1.15 + 2 * 1.1 + 1 * 1.0) / 6)   # LWMA of LOW
        self.assertAlmostEqual(upper[4], (3 * 1.15 + 2 * 1.2 + 1 * 1.3) / 6)   # LWMA of HIGH

    def test_m1_envelope_forming_bar(self):
        t = np.array([0, 30_000, 60_000], np.int64)
        bid = np.array([1.0, 1.2, 1.1]); ask = bid + 2 * TICK
        tk = Ticks("EURUSD", t, bid, ask, np.full(3, 20261006, np.int32))
        lower, upper, rng = C.m1_envelope(tk, period=2, dev=0.0)
        self.assertTrue(np.isnan(lower[0]))
        self.assertAlmostEqual(lower[2], (1.2 + 1.1) / 2)     # SMA of HIGH incl. forming bar
        self.assertAlmostEqual(upper[2], (1.0 + 1.1) / 2)     # SMA of LOW incl. forming bar
        self.assertAlmostEqual(rng[2], 0.0)


class SpreadScenarioTests(unittest.TestCase):
    def test_tickmill_scaled_keeps_mid_and_scales_spread(self):
        from hft_study import run_study as rs
        tk = make([0, 5, -3], spread_ticks=3)
        out = rs.apply_spread_model(tk, "tickmill_scaled")
        np.testing.assert_allclose((out.bid + out.ask) / 2, (tk.bid + tk.ask) / 2, rtol=0, atol=1e-15)
        np.testing.assert_allclose((out.ask - out.bid) / TICK, 1.0, atol=1e-9)   # 3 ticks * 1/3
        self.assertIs(rs.apply_spread_model(tk, "dukascopy"), tk)
        with self.assertRaises(ValueError):
            rs.apply_spread_model(tk, "zero")


if __name__ == "__main__":
    unittest.main()
