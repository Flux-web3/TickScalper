from __future__ import annotations

import contextlib
import csv
import json
import tempfile
import unittest
from io import StringIO
from pathlib import Path

from tickscalper_research.compare_cli import load_comparison_config, run_comparison_cli
from tickscalper_research.dataset import CANONICAL_QUOTE_COLUMNS, QuoteTick


TICK_SIZE = 0.0001


def make_ticks(count: int = 72) -> tuple[QuoteTick, ...]:
    pattern = [
        1.1000, 1.1003, 1.1006, 1.1009, 1.1008, 1.1006,
        1.1007, 1.1009, 1.1010, 1.1013, 1.1012, 1.1010,
        1.1011, 1.1013, 1.1014, 1.1017, 1.1016, 1.1014,
    ]
    result = []
    for index in range(count):
        mid = pattern[index % len(pattern)]
        spread = TICK_SIZE
        result.append(
            QuoteTick(
                time_msc=4_000_000 + index * 100,
                sequence=index,
                bid=mid - spread / 2,
                ask=mid + spread / 2,
                last=0.0,
                volume=0,
                volume_real=0.0,
                flags=0,
            )
        )
    return tuple(result)


def comparison_payload(experiment_id: str = "matched-cli-001") -> dict:
    return {
        "experiment_id": experiment_id,
        "train_fraction": 0.50,
        "validation_fraction": 0.20,
        "embargo_ms": 100,
        "str02": {
            "lookback_changes": 12,
            "min_impulse_ticks": 6.0,
            "min_directional_persistence": 0.70,
            "min_velocity_ticks_per_second": 3.0,
            "max_spread_ticks": 12.0,
            "max_intertick_gap_ms": 500,
            "max_feature_horizon_ms": 3000,
            "min_pullback_ticks": 2.0,
            "max_pullback_ticks": 8.0,
            "resume_ticks": 2.0,
            "setup_max_age_ms": 3000,
        },
        "str03": {
            "impulse_lookback_changes": 3,
            "min_impulse_displacement_ticks": 3.0,
            "min_impulse_persistence": 0.70,
            "min_pullback_quotes": 2,
            "max_pullback_quotes": 3,
            "min_pullback_depth_fraction": 0.20,
            "max_pullback_depth_fraction": 0.75,
            "breakout_buffer_ticks": 0.5,
            "max_setup_age_ms": 2000,
            "max_spread_ticks": 12.0,
            "max_intertick_gap_ms": 500,
        },
        "replay": {
            "instrument": "EURUSD",
            "broker_server": "Tickmill-Demo",
            "volume_lots": 0.1,
            "starting_equity_currency": 1000.0,
            "initial_stop_ticks": 10.0,
            "trailing_activation_ticks": 12.0,
            "trailing_distance_ticks": 8.0,
            "trailing_step_ticks": 2.0,
            "max_holding_ms": 60000,
            "max_spread_ticks": 12.0,
            "max_entry_gap_ms": 500,
            "entry_cooldown_ms": 1000,
            "swap_rollovers": [],
            "swap_schedule_complete": False,
        },
    }


def write_inputs(root: Path, experiment_id: str) -> tuple[Path, Path, Path, Path]:
    quotes_path = root / "quotes.csv"
    with quotes_path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(CANONICAL_QUOTE_COLUMNS)
        for tick in make_ticks():
            writer.writerow([
                tick.time_msc,
                tick.sequence,
                tick.bid,
                tick.ask,
                tick.last,
                tick.volume,
                tick.volume_real,
                tick.flags,
            ])

    cost_path = root / "costs.json"
    cost_path.write_text(json.dumps({
        "broker": "Tickmill",
        "server": "Tickmill-Demo",
        "symbol": "EURUSD",
        "account_currency": "USD",
        "execution_price_mode": "bid_ask",
        "tick_size": TICK_SIZE,
        "tick_value_per_lot": 10.0,
        "commission_per_lot_per_side": 1.0,
        "other_fees_per_lot_per_side": 0.0,
        "slippage_ticks_per_side": 0.5,
        "swap_long_per_lot_per_day": 0.0,
        "swap_short_per_lot_per_day": 0.0,
        "captured_at_utc": "2026-12-10T00:00:00Z",
        "source_evidence_sha256": "a" * 64,
    }), encoding="utf-8")

    metadata_path = root / "quotes.meta.json"
    ticks = make_ticks()
    metadata_path.write_text(json.dumps({
        "schema_version": "1.0",
        "exporter_version": "1.1.0",
        "exporter_source_commit": "b" * 40,
        "exporter_ex5_sha256": "c" * 64,
        "broker_company": "Tickmill Group",
        "broker_server": "Tickmill-Demo",
        "account_currency": "USD",
        "instrument": "EURUSD",
        "timestamp_unit": "unix_epoch_milliseconds_utc",
        "from_utc_epoch_ms": ticks[0].time_msc,
        "to_utc_epoch_ms": ticks[-1].time_msc,
        "first_tick_time_msc": ticks[0].time_msc,
        "last_tick_time_msc": ticks[-1].time_msc,
        "record_count": len(ticks),
        "copy_mode": "COPY_TICKS_ALL",
        "same_millisecond_records_preserved": True,
        "trade_tick_size": TICK_SIZE,
        "tick_value_per_lot": 10.0,
        "contract_size": 100000.0,
        "digits": 5,
        "volume_min": 0.01,
        "volume_step": 0.01,
        "volume_max": 100.0,
        "execution_mode": 1,
        "filling_mode_flags": 3,
        "terminal_build": 6380,
    }), encoding="utf-8")

    config_path = root / "comparison.json"
    config_path.write_text(json.dumps(comparison_payload(experiment_id)), encoding="utf-8")
    return quotes_path, metadata_path, cost_path, config_path


class MatchedComparisonCliTests(unittest.TestCase):
    def test_loader_rejects_unknown_fields_and_boolean_split_fraction(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "comparison.json"
            payload = comparison_payload()
            payload["unreviewed"] = True
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "root fields mismatch"):
                load_comparison_config(path)

            payload = comparison_payload()
            payload["train_fraction"] = True
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "JSON numbers"):
                load_comparison_config(path)

            payload = comparison_payload()
            payload["str02"]["unreviewed_threshold"] = 99.0
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "str02 fields mismatch"):
                load_comparison_config(path)

    def test_cli_writes_matched_report_and_immutable_completion_events(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            quotes_path, metadata_path, cost_path, config_path = write_inputs(root, "matched-cli-001")
            output_path = root / "reports" / "matched.json"
            event_root = root / "events"

            stdout = StringIO()
            with contextlib.redirect_stdout(stdout):
                code = run_comparison_cli([
                    "--quotes", str(quotes_path),
                    "--metadata", str(metadata_path),
                    "--cost-model", str(cost_path),
                    "--config", str(config_path),
                    "--source-commit", "b" * 40,
                    "--output", str(output_path),
                    "--experiment-dir", str(event_root),
                ])
            self.assertEqual(code, 0)
            report = json.loads(output_path.read_text(encoding="utf-8"))
            self.assertEqual(report["comparison_id"], "STR-02-v0.1.6-vs-STR-03-v0.1.0")
            self.assertEqual(set(report["partitions"]), {"train", "validation", "test"})

            event_dir = event_root / "matched-cli-001"
            events = sorted(event_dir.glob("*.json"))
            self.assertEqual([path.name for path in events], [
                "000001.json", "000002.json", "000003.json"
            ])
            completed = json.loads(events[-1].read_text(encoding="utf-8"))
            self.assertEqual(completed["event_type"], "RUN_COMPLETED")
            self.assertEqual(completed["strategy_id"], "STR-02-v0.1.6-vs-STR-03-v0.1.0")
            self.assertEqual(len(completed["result_sha256"]), 64)

    def test_cli_preserves_existing_report_and_records_failed_run(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            quotes_path, metadata_path, cost_path, config_path = write_inputs(root, "matched-cli-existing")
            output_path = root / "existing.json"
            output_path.write_text("KEEP", encoding="utf-8")
            event_root = root / "events"

            stderr = StringIO()
            with contextlib.redirect_stderr(stderr):
                code = run_comparison_cli([
                    "--quotes", str(quotes_path),
                    "--metadata", str(metadata_path),
                    "--cost-model", str(cost_path),
                    "--config", str(config_path),
                    "--source-commit", "b" * 40,
                    "--output", str(output_path),
                    "--experiment-dir", str(event_root),
                ])
            self.assertEqual(code, 2)
            self.assertEqual(output_path.read_text(encoding="utf-8"), "KEEP")
            failed = json.loads(
                (event_root / "matched-cli-existing" / "000003.json").read_text(encoding="utf-8")
            )
            self.assertEqual(failed["event_type"], "RUN_FAILED")


if __name__ == "__main__":
    unittest.main()