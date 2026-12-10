from __future__ import annotations

import csv
import json
import tempfile
import unittest
from pathlib import Path

from tickscalper_research.costs import load_cost_model
from tickscalper_research.dataset import CANONICAL_QUOTE_COLUMNS, QuoteTick, load_quote_csv, sha256_file
from tickscalper_research.registry import append_experiment_event
from tickscalper_research.splits import split_chronologically
from tickscalper_research.str03 import STR03Config, evaluate_str03


TICK_SIZE = 0.0001


def quote(index: int, mid: float, *, spread_ticks: float = 1.0) -> QuoteTick:
    spread = TICK_SIZE * spread_ticks
    return QuoteTick(
        time_msc=1_000_000 + index * 100,
        sequence=index,
        bid=mid - spread / 2,
        ask=mid + spread / 2,
        last=0.0,
        volume=0,
        volume_real=0.0,
        flags=0,
    )


def str03_config(**overrides) -> STR03Config:
    values = {
        "impulse_lookback_changes": 3,
        "min_impulse_displacement_ticks": 3.0,
        "min_impulse_persistence": 0.70,
        "min_pullback_quotes": 2,
        "max_pullback_quotes": 3,
        "min_pullback_depth_fraction": 0.20,
        "max_pullback_depth_fraction": 0.75,
        "breakout_buffer_ticks": 0.5,
        "max_setup_age_ms": 2_000,
        "max_spread_ticks": 2.0,
        "max_intertick_gap_ms": 200,
    }
    values.update(overrides)
    return STR03Config(**values)


class DatasetTests(unittest.TestCase):
    def test_validate_tick_order_rejects_non_quote_objects(self):
        from tickscalper_research.dataset import validate_tick_order
        with self.assertRaisesRegex(ValueError, "invalid quote record type"):
            validate_tick_order([object()])

    def test_csv_preserves_identical_records_with_distinct_source_sequences(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "quotes.csv"
            row = [1_000_000, 5, 1.1, 1.1001, 0, 0, 0, 3]
            with path.open("w", newline="", encoding="utf-8") as handle:
                writer = csv.writer(handle)
                writer.writerow(CANONICAL_QUOTE_COLUMNS)
                writer.writerow(row)
                row[1] = 6
                writer.writerow(row)
            ticks = load_quote_csv(path)
            self.assertEqual(len(ticks), 2)
            self.assertEqual(ticks[0].time_msc, ticks[1].time_msc)
            self.assertNotEqual(ticks[0].sequence, ticks[1].sequence)
            self.assertEqual(len(sha256_file(path)), 64)


    def test_quote_tick_rejects_boolean_and_fractional_identity_fields(self):
        with self.assertRaisesRegex(ValueError, "time_msc must be an integer"):
            QuoteTick(True, 0, 1.1, 1.1001, 0.0, 0, 0.0, 0)
        with self.assertRaisesRegex(ValueError, "sequence must be an integer"):
            QuoteTick(1_000_000, 1.5, 1.1, 1.1001, 0.0, 0, 0.0, 0)
        with self.assertRaisesRegex(ValueError, "volume must be an integer"):
            QuoteTick(1_000_000, 0, 1.1, 1.1001, 0.0, True, 0.0, 0)

    def test_csv_rejects_out_of_order_or_non_increasing_sequence(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "quotes.csv"
            with path.open("w", newline="", encoding="utf-8") as handle:
                writer = csv.writer(handle)
                writer.writerow(CANONICAL_QUOTE_COLUMNS)
                writer.writerow([1_000_100, 2, 1.1, 1.1001, 0, 0, 0, 3])
                writer.writerow([1_000_000, 1, 1.1, 1.1001, 0, 0, 0, 3])
            with self.assertRaises(ValueError):
                load_quote_csv(path)


class STR03Tests(unittest.TestCase):

    def test_str03_config_rejects_boolean_counts_and_fractional_time_limits(self):
        values = {
            "impulse_lookback_changes": 3,
            "min_impulse_displacement_ticks": 3.0,
            "min_impulse_persistence": 0.70,
            "min_pullback_quotes": 2,
            "max_pullback_quotes": 3,
            "min_pullback_depth_fraction": 0.20,
            "max_pullback_depth_fraction": 0.75,
            "breakout_buffer_ticks": 0.5,
            "max_setup_age_ms": 2_000,
            "max_spread_ticks": 2.0,
            "max_intertick_gap_ms": 200,
        }
        with self.assertRaisesRegex(ValueError, "impulse_lookback_changes"):
            STR03Config(**{**values, "impulse_lookback_changes": True})
        with self.assertRaisesRegex(ValueError, "max_setup_age_ms"):
            STR03Config(**{**values, "max_setup_age_ms": 2000.5})

    def test_long_micro_pullback_emits_one_non_trading_candidate(self):
        mids = [1.1000, 1.1001, 1.1002, 1.1004, 1.1003, 1.1002, 1.1005, 1.1006]
        ticks = [quote(index, mid) for index, mid in enumerate(mids)]
        signals = evaluate_str03(ticks, trade_tick_size=TICK_SIZE, config=str03_config())
        self.assertEqual(len(signals), 1)
        self.assertEqual(signals[0].direction, "BUY")
        self.assertEqual(signals[0].pivot_sequence, 3)
        self.assertAlmostEqual(signals[0].pullback_depth_fraction, 0.5)
        self.assertEqual(signals[0].reason_code, "STR03_MICRO_PULLBACK_BREAKOUT")

    def test_short_micro_pullback_is_symmetric(self):
        mids = [1.1004, 1.1003, 1.1002, 1.1000, 1.1001, 1.1002, 1.0999]
        ticks = [quote(index, mid) for index, mid in enumerate(mids)]
        signals = evaluate_str03(ticks, trade_tick_size=TICK_SIZE, config=str03_config())
        self.assertEqual(len(signals), 1)
        self.assertEqual(signals[0].direction, "SELL")
        self.assertEqual(signals[0].pivot_sequence, 3)

    def test_wide_spread_and_overdeep_pullback_are_rejected(self):
        wide = [
            quote(0, 1.1000), quote(1, 1.1001), quote(2, 1.1002),
            quote(3, 1.1004), quote(4, 1.1003), quote(5, 1.1002),
            quote(6, 1.1005, spread_ticks=5.0),
        ]
        self.assertEqual(evaluate_str03(wide, trade_tick_size=TICK_SIZE, config=str03_config()), ())

        deep_mids = [1.1000, 1.1001, 1.1002, 1.1004, 1.1002, 1.1000, 1.1005]
        deep = [quote(index, mid) for index, mid in enumerate(deep_mids)]
        self.assertEqual(evaluate_str03(deep, trade_tick_size=TICK_SIZE, config=str03_config()), ())


class SplitTests(unittest.TestCase):
    def test_split_is_chronological_and_applies_time_embargo(self):
        ticks = [quote(index, 1.1000 + index * TICK_SIZE) for index in range(12)]
        split = split_chronologically(
            ticks,
            train_fraction=0.50,
            validation_fraction=0.25,
            embargo_ms=100,
        )
        self.assertTrue(split.train[-1].time_msc < split.validation[0].time_msc)
        self.assertGreater(
            split.validation[0].time_msc - split.train[-1].time_msc,
            100,
        )
        self.assertGreater(
            split.test[0].time_msc - split.validation[-1].time_msc,
            100,
        )
        self.assertEqual(
            len(split.train) + len(split.validation) + len(split.test) + split.embargoed_count,
            len(ticks),
        )



    def test_split_rejects_boolean_nan_and_fractional_embargo_inputs(self):
        ticks = [quote(index, 1.1000 + index * TICK_SIZE) for index in range(12)]
        with self.assertRaisesRegex(ValueError, "train_fraction"):
            split_chronologically(
                ticks,
                train_fraction=True,
                validation_fraction=0.25,
                embargo_ms=0,
            )
        with self.assertRaisesRegex(ValueError, "validation_fraction"):
            split_chronologically(
                ticks,
                train_fraction=0.50,
                validation_fraction=float("nan"),
                embargo_ms=0,
            )
        with self.assertRaisesRegex(ValueError, "embargo_ms"):
            split_chronologically(
                ticks,
                train_fraction=0.50,
                validation_fraction=0.25,
                embargo_ms=1.5,
            )

    def test_timestamp_groups_are_not_split_across_partitions(self):
        ticks = []
        for index in range(12):
            time_msc = 2_000_000 + (index // 2) * 1_000
            ticks.append(
                QuoteTick(
                    time_msc=time_msc,
                    sequence=index,
                    bid=1.1000 + index * TICK_SIZE,
                    ask=1.1001 + index * TICK_SIZE,
                    last=0.0,
                    volume=0,
                    volume_real=0.0,
                    flags=0,
                )
            )
        split = split_chronologically(
            ticks,
            train_fraction=0.42,
            validation_fraction=0.25,
            embargo_ms=0,
        )
        train_times = {tick.time_msc for tick in split.train}
        validation_times = {tick.time_msc for tick in split.validation}
        test_times = {tick.time_msc for tick in split.test}
        self.assertFalse(train_times & validation_times)
        self.assertFalse(validation_times & test_times)
        self.assertFalse(train_times & test_times)


class CostAndRegistryTests(unittest.TestCase):
    def valid_cost_payload(self):
        return {
            "broker": "Tickmill",
            "server": "Tickmill-Demo",
            "symbol": "EURUSD",
            "account_currency": "USD",
            "execution_price_mode": "bid_ask",
            "tick_size": 0.00001,
            "tick_value_per_lot": 1.0,
            "commission_per_lot_per_side": 3.5,
            "other_fees_per_lot_per_side": 0.0,
            "slippage_ticks_per_side": 0.5,
            "swap_long_per_lot_per_day": -1.0,
            "swap_short_per_lot_per_day": 0.5,
            "captured_at_utc": "2026-12-10T00:00:00Z",
            "source_evidence_sha256": "a" * 64,
        }

    def test_cost_model_requires_complete_broker_evidence_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "costs.json"
            payload = self.valid_cost_payload()
            path.write_text(json.dumps(payload), encoding="utf-8")
            self.assertEqual(load_cost_model(path).symbol, "EURUSD")
            del payload["commission_per_lot_per_side"]
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "missing cost-model fields"):
                load_cost_model(path)



    def test_cost_model_rejects_boolean_numeric_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "costs.json"
            payload = self.valid_cost_payload()
            payload["tick_size"] = True
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "tick_size must be a finite number"):
                load_cost_model(path)

    def test_non_utc_cost_timestamp_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "costs.json"
            payload = self.valid_cost_payload()
            payload["captured_at_utc"] = "2026-12-10T01:00:00+01:00"
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "expressed in UTC"):
                load_cost_model(path)

    def test_experiment_event_is_immutable_and_hash_bound(self):
        event = {
            "schema_version": "1.0",
            "event_id": "str03-run-001-start",
            "experiment_id": "str03-run-001",
            "sequence": 1,
            "event_type": "RUN_STARTED",
            "status": "RUNNING",
            "recorded_at_utc": "2026-12-10T00:00:00Z",
            "strategy_id": "STR-03",
            "strategy_version": "0.1.0",
            "source_commit": "b" * 40,
            "dataset_sha256": "c" * 64,
            "cost_model_sha256": "d" * 64,
            "config_sha256": "e" * 64,
            "result_sha256": None,
            "instrument": "EURUSD",
            "broker_server": "Tickmill-Demo",
            "details": "Deterministic replay started.",
        }
        with tempfile.TemporaryDirectory() as directory:
            written = append_experiment_event(directory, event)
            self.assertTrue(written.exists())
            with self.assertRaises(FileExistsError):
                append_experiment_event(directory, event)
            self.assertEqual(json.loads(written.read_text(encoding="utf-8"))["source_commit"], "b" * 40)


    def test_registry_requires_contiguous_sequence_and_unique_event_ids(self):
        first = {
            "schema_version": "1.0",
            "event_id": "str03-run-003-start",
            "experiment_id": "str03-run-003",
            "sequence": 1,
            "event_type": "RUN_STARTED",
            "status": "RUNNING",
            "recorded_at_utc": "2026-12-10T00:00:00Z",
            "strategy_id": "STR-03",
            "strategy_version": "0.1.0",
            "source_commit": "b" * 40,
            "dataset_sha256": "c" * 64,
            "cost_model_sha256": "d" * 64,
            "config_sha256": "e" * 64,
            "result_sha256": None,
            "instrument": "EURUSD",
            "broker_server": "Tickmill-Demo",
            "details": "start",
        }
        with tempfile.TemporaryDirectory() as directory:
            append_experiment_event(directory, first)
            skipped = {**first, "event_id": "str03-run-003-skipped", "sequence": 3}
            with self.assertRaisesRegex(ValueError, "next value"):
                append_experiment_event(directory, skipped)
            duplicate = {**first, "sequence": 2}
            with self.assertRaisesRegex(ValueError, "event_id must be unique"):
                append_experiment_event(directory, duplicate)

    def test_completed_experiment_requires_result_hash(self):
        event = {
            "schema_version": "1.0",
            "event_id": "str03-run-002-complete",
            "experiment_id": "str03-run-002",
            "sequence": 1,
            "event_type": "RUN_COMPLETED",
            "status": "COMPLETE",
            "recorded_at_utc": "2026-12-10T00:00:00Z",
            "strategy_id": "STR-03",
            "strategy_version": "0.1.0",
            "source_commit": "b" * 40,
            "dataset_sha256": "c" * 64,
            "cost_model_sha256": "d" * 64,
            "config_sha256": "e" * 64,
            "result_sha256": None,
            "instrument": "EURUSD",
            "broker_server": "Tickmill-Demo",
            "details": "Run complete but result missing.",
        }
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, "result_sha256"):
                append_experiment_event(directory, event)


if __name__ == "__main__":
    unittest.main()