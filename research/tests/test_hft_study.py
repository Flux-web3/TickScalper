"""Correctness tests for the seconds-horizon study simulator and features
(synthetic data; no market data needed)."""
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from hft_study.data import Ticks  # noqa: E402
from hft_study.sim import Execution, ExitRules, simulate  # noqa: E402
from hft_study import strategies as S  # noqa: E402

TICK = 1e-5


def make(mids, times=None, spread_ticks=2, day=20261006):
    mids = np.asarray(mids, float) * TICK + 1.1
    t = np.arange(len(mids), dtype=np.int64) * 100 if times is None else np.asarray(times, np.int64)
    half = spread_ticks * TICK / 2
    return Ticks("EURUSD", t, mids - half, mids + half, np.full(len(mids), day, np.int32))


class SimTests(unittest.TestCase):
    def test_position_closed_at_segment_end_never_uses_next_segment(self):
        # two segments (days); the long would hit TP only on the second one
        mids = [0, 0, 1, 1, 1, 50, 50]
        tk = make(mids)
        tk.day[:5] = 1; tk.day[5:] = 2
        ex = Execution(latency_ms=0, commission_ticks=0, cooldown_ms=0)
        tr = simulate(tk, np.array([0]), np.array([1]), ExitRules(sl_ticks=50, tp_ticks=10, max_hold_ms=60_000), ex)
        self.assertEqual(len(tr), 1)
        self.assertEqual(tr.exit_reason[0], 4)           # data_end, not the next segment's TP
        self.assertEqual(tr.exit_t[0], 400)

    def test_long_entry_after_latency_at_ask_and_tp_at_price(self):
        tk = make([0, 0, 0, 1, 2, 3, 4, 5, 20, 20])
        ex = Execution(latency_ms=150, commission_ticks=6, cooldown_ms=0)
        tr = simulate(tk, np.array([0]), np.array([1]), ExitRules(sl_ticks=50, tp_ticks=10, max_hold_ms=10_000), ex)
        self.assertEqual(len(tr), 1)
        self.assertEqual(tr.entry_t[0], 200)            # first quote at/after 0+150 ms
        self.assertAlmostEqual(tr.net_ticks[0], 10 - 6, places=6)
        self.assertEqual(tr.exit_reason[0], 1)

    def test_stop_gap_is_filled_at_crossing_quote_not_stop_price(self):
        tk = make([0, 0, 0, -1, -30, -30])
        ex = Execution(latency_ms=0, commission_ticks=0, cooldown_ms=0)
        tr = simulate(tk, np.array([0]), np.array([1]), ExitRules(sl_ticks=5, max_hold_ms=10_000), ex)
        # entry ask = +1 tick; exit bid at -30 mid = -31 ticks -> -32
        self.assertAlmostEqual(tr.net_ticks[0], -32, places=6)
        self.assertEqual(tr.exit_reason[0], 0)

    def test_time_exit_pays_latency(self):
        tk = make([0] * 200)
        tk.bid[108:] -= 10 * TICK; tk.ask[108:] -= 10 * TICK  # after trigger (10.5 s), before fill (11 s)
        ex = Execution(latency_ms=500, commission_ticks=0, cooldown_ms=0)
        tr = simulate(tk, np.array([0]), np.array([1]), ExitRules(sl_ticks=100, max_hold_ms=10_000), ex)
        # entry at t=500; time trigger at >=10500 (t=10500); fill at >= 11000 (moved -10)
        self.assertEqual(tr.exit_t[0], 11_000)
        self.assertAlmostEqual(tr.net_ticks[0], -2 - 10, places=6)

    def test_trailing_stop_uses_completed_quotes_only(self):
        # A single spike quote cannot both arm and trigger the trail on itself.
        tk = make([0, 0, 0, 30, 30, 21, 21])
        ex = Execution(latency_ms=0, commission_ticks=0, cooldown_ms=0)
        tr = simulate(tk, np.array([0]), np.array([1]),
                      ExitRules(sl_ticks=50, trail_start_ticks=10, trail_dist_ticks=8, max_hold_ms=10_000), ex)
        # peak bid fav = 30-1-1 = 28 ticks; trail at 20; bid at mid21 -> fav 21-2=19 <= 20 -> exit
        self.assertEqual(tr.exit_reason[0], 0)
        self.assertAlmostEqual(tr.net_ticks[0], 19, places=6)

    def test_one_position_at_a_time(self):
        tk = make([0] * 100)
        ex = Execution(latency_ms=0, commission_ticks=0, cooldown_ms=0)
        tr = simulate(tk, np.array([0, 5, 30]), np.array([1, 1, 1]), ExitRules(sl_ticks=50, max_hold_ms=2_000), ex)
        self.assertEqual(len(tr), 2)  # the signal at 500 ms falls inside the first trade (exit at 2 s)

    def test_no_fill_across_day_boundary(self):
        tk = make([0, 0, 0, 0])
        tk.day[2:] = 20261007
        tr = simulate(tk, np.array([1]), np.array([1]), ExitRules(sl_ticks=5), Execution(latency_ms=150))
        self.assertEqual(len(tr), 0)


class CausalityTests(unittest.TestCase):
    def test_features_do_not_look_ahead(self):
        S.clear_cache()
        rng = np.random.default_rng(1)
        mids = np.cumsum(rng.integers(-2, 3, 20_000))
        times = np.cumsum(rng.integers(20, 400, 20_000))
        a = make(mids, times)
        b = make(mids, times)
        cut = 15_000
        ramp = np.arange(len(mids) - cut) * 3 * TICK
        b.bid[cut:] += ramp; b.ask[cut:] += ramp  # alter the future only
        for fa, fb in ((S.window_move(a, 1000), S.window_move(b, 1000)),
                       (S.rolling_sigma(a, 1000), S.rolling_sigma(b, 1000)),
                       (S.nchange_features(a, 12)[0], S.nchange_features(b, 12)[0])):
            np.testing.assert_array_equal(fa[:cut], fb[:cut])
            # non-vacuous: the altered future does change the later values
            self.assertFalse(np.array_equal(fa[cut + 100:], fb[cut + 100:], equal_nan=True))

    def test_pullback_machine_fires_on_impulse_pullback_resume(self):
        mids = [0, 0, 0, 2, 4, 6, 8, 6, 5, 7, 9, 9]
        tk = make(mids)
        imp = np.zeros(len(mids), int); imp[6] = 1
        n = len(mids)
        idx, d = S.pullback_machine(tk, imp, np.full(n, 2.0), np.full(n, 8.0), np.full(n, 2.0),
                                    np.ones(n, bool), 3000)
        self.assertEqual(list(idx), [9]); self.assertEqual(list(d), [1])

    def test_pullback_too_deep_resets(self):
        mids = [0, 0, 8, 8, -5, 10]
        tk = make(mids)
        imp = np.zeros(len(mids), int); imp[2] = 1
        n = len(mids)
        idx, _ = S.pullback_machine(tk, imp, np.full(n, 2.0), np.full(n, 8.0), np.full(n, 2.0),
                                    np.ones(n, bool), 3000)
        self.assertEqual(len(idx), 0)


if __name__ == "__main__":
    unittest.main()
