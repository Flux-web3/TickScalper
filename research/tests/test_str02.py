from __future__ import annotations

import unittest

from tickscalper_research.dataset import QuoteTick
from tickscalper_research.str02 import STR02Config, evaluate_str02


TICK_SIZE = 0.0001


def quote(index: int, mid: float, *, spread_ticks: float = 1.0, time_step_ms: int = 100) -> QuoteTick:
    spread = TICK_SIZE * spread_ticks
    return QuoteTick(
        time_msc=3_000_000 + index * time_step_ms,
        sequence=index,
        bid=mid - spread / 2,
        ask=mid + spread / 2,
        last=0.0,
        volume=0,
        volume_real=0.0,
        flags=0,
    )


def config(**overrides) -> STR02Config:
    values = {
        "lookback_changes": 3,
        "min_impulse_ticks": 6.0,
        "min_directional_persistence": 0.70,
        "min_velocity_ticks_per_second": 3.0,
        "max_spread_ticks": 12.0,
        "max_intertick_gap_ms": 500,
        "max_feature_horizon_ms": 3_000,
        "min_pullback_ticks": 2.0,
        "max_pullback_ticks": 8.0,
        "resume_ticks": 2.0,
        "setup_max_age_ms": 3_000,
    }
    values.update(overrides)
    return STR02Config(**values)


class STR02ParityTests(unittest.TestCase):
    def test_buy_impulse_pullback_resume_sequence_emits_one_candidate(self):
        mids = [
            1.1000, 1.1003, 1.1006, 1.1009,
            1.1008, 1.1006, 1.1007, 1.1009,
        ]
        signals = evaluate_str02(
            [quote(index, mid) for index, mid in enumerate(mids)],
            trade_tick_size=TICK_SIZE,
            config=config(),
        )
        self.assertEqual(len(signals), 1)
        self.assertEqual(signals[0].direction, "BUY")
        self.assertEqual(signals[0].sequence, 7)
        self.assertEqual(signals[0].setup_started_msc, 3_000_300)
        self.assertAlmostEqual(signals[0].pullback_depth_ticks, 3.0)
        self.assertAlmostEqual(signals[0].continuation_ticks, 3.0)
        self.assertEqual(
            signals[0].reason_code,
            "STR02_TICK_PULLBACK_CONTINUATION_CANDIDATE",
        )

    def test_sell_impulse_pullback_resume_sequence_is_symmetric(self):
        mids = [
            1.1009, 1.1006, 1.1003, 1.1000,
            1.1001, 1.1003, 1.1002, 1.1000,
        ]
        signals = evaluate_str02(
            [quote(index, mid) for index, mid in enumerate(mids)],
            trade_tick_size=TICK_SIZE,
            config=config(),
        )
        self.assertEqual(len(signals), 1)
        self.assertEqual(signals[0].direction, "SELL")
        self.assertEqual(signals[0].sequence, 7)
        self.assertAlmostEqual(signals[0].pullback_depth_ticks, 3.0)
        self.assertAlmostEqual(signals[0].continuation_ticks, 3.0)

    def test_no_signal_before_resume_threshold_is_met(self):
        mids = [
            1.1000, 1.1003, 1.1006, 1.1009,
            1.1008, 1.1006, 1.1007,
        ]
        signals = evaluate_str02(
            [quote(index, mid) for index, mid in enumerate(mids)],
            trade_tick_size=TICK_SIZE,
            config=config(),
        )
        self.assertEqual(signals, ())

    def test_pullback_deeper_than_eight_ticks_resets_setup(self):
        mids = [1.1000, 1.1002, 1.1004, 1.1006, 1.0997]
        signals = evaluate_str02(
            [quote(index, mid) for index, mid in enumerate(mids)],
            trade_tick_size=TICK_SIZE,
            config=config(max_pullback_ticks=8.0),
        )
        self.assertEqual(signals, ())

    def test_quality_gated_quote_does_not_advance_or_clear_setup(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1003),
            quote(2, 1.1006),
            quote(3, 1.1009),
            quote(4, 1.1008),
            quote(5, 1.1006, spread_ticks=20.0),
            quote(6, 1.1006),
            quote(7, 1.1007),
            quote(8, 1.1009),
        ]
        signals = evaluate_str02(
            ticks,
            trade_tick_size=TICK_SIZE,
            config=config(),
        )
        self.assertEqual(len(signals), 1)
        self.assertEqual(signals[0].sequence, 8)

    def test_excessive_intertick_gap_blocks_impulse_arming(self):
        ticks = [
            quote(0, 1.1000, time_step_ms=600),
            quote(1, 1.1002, time_step_ms=600),
            quote(2, 1.1004, time_step_ms=600),
            quote(3, 1.1006, time_step_ms=600),
            quote(4, 1.1005, time_step_ms=600),
        ]
        signals = evaluate_str02(
            ticks,
            trade_tick_size=TICK_SIZE,
            config=config(max_intertick_gap_ms=500),
        )
        self.assertEqual(signals, ())

    def test_invalid_tick_size_and_invalid_pullback_bounds_are_rejected(self):
        with self.assertRaises(ValueError):
            config(min_pullback_ticks=8.0, max_pullback_ticks=8.0)
        with self.assertRaises(ValueError):
            evaluate_str02(
                [quote(0, 1.1000), quote(1, 1.1001)],
                trade_tick_size=0.0,
                config=config(),
            )


if __name__ == "__main__":
    unittest.main()