from __future__ import annotations

import contextlib
import csv
import json
import tempfile
import unittest
from pathlib import Path
from io import StringIO

from tickscalper_research.cli import load_run_config, run_cli
from tickscalper_research.pipeline import (
    build_matched_strategy_comparison_report,
    build_str03_research_report,
)
from tickscalper_research.dataset import CANONICAL_QUOTE_COLUMNS, QuoteTick, sha256_file
from tickscalper_research.costs import CostModel
from tickscalper_research.backtest import ReplayConfig
from tickscalper_research.str02 import STR02Config
from tickscalper_research.str03 import STR03Config


TICK_SIZE = 0.0001


def make_ticks(count: int = 72) -> tuple[QuoteTick, ...]:
    # Repeat a deterministic impulse/pullback/breakout shape. This is synthetic
    # test data, never represented as a broker observation or performance result.
    pattern = [
        1.1000, 1.1001, 1.1002, 1.1004, 1.1003, 1.1002,
        1.1005, 1.1006, 1.1007, 1.1009, 1.1008, 1.1007,
        1.1010, 1.1011, 1.1012, 1.1014, 1.1013, 1.1012,
    ]
    ticks = []
    for index in range(count):
        mid = pattern[index % len(pattern)]
        spread = TICK_SIZE
        ticks.append(
            QuoteTick(
                time_msc=2_000_000 + index * 100,
                sequence=index,
                bid=mid - spread / 2,
                ask=mid + spread / 2,
                last=0.0,
                volume=0,
                volume_real=0.0,
                flags=0,
            )
        )
    return tuple(ticks)


def make_costs() -> CostModel:
    return CostModel(
        broker="Tickmill",
        server="Tickmill-Demo",
        symbol="EURUSD",
        account_currency="USD",
        execution_price_mode="bid_ask",
        tick_size=TICK_SIZE,
        tick_value_per_lot=10.0,
        commission_per_lot_per_side=1.0,
        other_fees_per_lot_per_side=0.0,
        slippage_ticks_per_side=0.5,
        swap_long_per_lot_per_day=0.0,
        swap_short_per_lot_per_day=0.0,
        captured_at_utc="2026-12-10T00:00:00Z",
        source_evidence_sha256="a" * 64,
    )


def make_strategy() -> STR03Config:
    return STR03Config(
        impulse_lookback_changes=3,
        min_impulse_displacement_ticks=3.0,
        min_impulse_persistence=0.70,
        min_pullback_quotes=2,
        max_pullback_quotes=3,
        min_pullback_depth_fraction=0.20,
        max_pullback_depth_fraction=0.75,
        breakout_buffer_ticks=0.5,
        max_setup_age_ms=2_000,
        max_spread_ticks=2.0,
        max_intertick_gap_ms=200,
    )


def make_replay() -> ReplayConfig:
    return ReplayConfig(
        instrument="EURUSD",
        broker_server="Tickmill-Demo",
        volume_lots=0.1,
        starting_equity_currency=1_000.0,
        initial_stop_ticks=10.0,
        trailing_activation_ticks=100.0,
        trailing_distance_ticks=2.0,
        trailing_step_ticks=1.0,
        max_holding_ms=500,
        max_spread_ticks=2.0,
        max_entry_gap_ms=200,
        entry_cooldown_ms=0,
        swap_rollovers=(),
        swap_schedule_complete=False,
    )


def run_config_payload(experiment_id: str = "pipeline-run-001") -> dict:
    return {
        "experiment_id": experiment_id,
        "train_fraction": 0.50,
        "validation_fraction": 0.20,
        "embargo_ms": 0,
        "strategy": {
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
        },
        "replay": {
            "instrument": "EURUSD",
            "broker_server": "Tickmill-Demo",
            "volume_lots": 0.1,
            "starting_equity_currency": 1_000.0,
            "initial_stop_ticks": 10.0,
            "trailing_activation_ticks": 100.0,
            "trailing_distance_ticks": 2.0,
            "trailing_step_ticks": 1.0,
            "max_holding_ms": 500,
            "max_spread_ticks": 2.0,
            "max_entry_gap_ms": 200,
            "entry_cooldown_ms": 0,
            "swap_rollovers": [],
            "swap_schedule_complete": False,
        },
    }


def write_quotes(path: Path, ticks: tuple[QuoteTick, ...]) -> None:
    with path.open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(CANONICAL_QUOTE_COLUMNS)
        for tick in ticks:
            writer.writerow([
                tick.time_msc, tick.sequence, tick.bid, tick.ask, tick.last,
                tick.volume, tick.volume_real, tick.flags,
            ])


def write_metadata(path: Path, ticks: tuple[QuoteTick, ...]) -> None:
    metadata = {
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
    }
    path.write_text(json.dumps(metadata), encoding="utf-8")


class PipelineTests(unittest.TestCase):
    def test_report_has_independent_chronological_partitions(self):
        ticks = make_ticks()
        report = build_str03_research_report(
            ticks,
            costs=make_costs(),
            strategy_config=make_strategy(),
            replay_config=make_replay(),
            train_fraction=0.50,
            validation_fraction=0.20,
            embargo_ms=200,
            experiment_id="pipeline-run-001",
            source_commit="b" * 40,
            dataset_sha256="c" * 64,
            cost_model_sha256="d" * 64,
            config_sha256="e" * 64,
        )
        self.assertEqual(report["strategy_id"], "STR-03")
        partitions = report["partitions"]
        self.assertEqual(set(partitions), {"train", "validation", "test"})
        self.assertEqual(
            sum(part["quote_count"] for part in partitions.values())
            + report["split"]["embargoed_quote_count"],
            len(ticks),
        )
        self.assertLess(
            partitions["train"]["range_end_time_msc"],
            partitions["validation"]["range_start_time_msc"],
        )
        self.assertLess(
            partitions["validation"]["range_end_time_msc"],
            partitions["test"]["range_start_time_msc"],
        )
        self.assertEqual(report["source_commit"], "b" * 40)

    def test_run_config_loader_rejects_unknown_fields_and_boolean_fractions(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "run.json"
            payload = run_config_payload()
            payload["unreviewed_option"] = True
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "root fields mismatch"):
                load_run_config(path)

            payload = run_config_payload()
            payload["train_fraction"] = True
            path.write_text(json.dumps(payload), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "JSON numbers"):
                load_run_config(path)

    def test_cli_writes_report_and_immutable_completion_events(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            quotes_path = root / "quotes.csv"
            cost_path = root / "costs.json"
            metadata_path = root / "quotes.meta.json"
            config_path = root / "run.json"
            output_path = root / "output" / "report.json"
            event_root = root / "events"

            write_quotes(quotes_path, make_ticks())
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
            write_metadata(metadata_path, make_ticks())
            config_path.write_text(json.dumps(run_config_payload()), encoding="utf-8")

            output = StringIO()
            with contextlib.redirect_stdout(output):
                code = run_cli([
                    "--quotes", str(quotes_path),
                    "--metadata", str(metadata_path),
                    "--cost-model", str(cost_path),
                    "--config", str(config_path),
                    "--source-commit", "b" * 40,
                    "--output", str(output_path),
                    "--experiment-dir", str(event_root),
                ])
            self.assertEqual(code, 0)
            self.assertTrue(output_path.exists())
            report = json.loads(output_path.read_text(encoding="utf-8"))
            self.assertEqual(report["experiment_id"], "pipeline-run-001")
            self.assertEqual(report["export_metadata_sha256"], sha256_file(metadata_path))

            event_dir = event_root / "pipeline-run-001"
            events = sorted(event_dir.glob("*.json"))
            self.assertEqual([path.name for path in events], [
                "000001.json", "000002.json", "000003.json"
            ])
            completed = json.loads(events[-1].read_text(encoding="utf-8"))
            self.assertEqual(completed["event_type"], "RUN_COMPLETED")
            self.assertEqual(len(completed["result_sha256"]), 64)

    def test_cli_does_not_delete_or_overwrite_an_existing_report(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            quotes_path = root / "quotes.csv"
            cost_path = root / "costs.json"
            config_path = root / "run.json"
            output_path = root / "keep.json"
            metadata_path = root / "quotes.meta.json"
            event_root = root / "events"

            write_quotes(quotes_path, make_ticks())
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
            write_metadata(metadata_path, make_ticks())
            config_path.write_text(
                json.dumps(run_config_payload("existing-output-run")),
                encoding="utf-8",
            )
            output_path.write_text("KEEP", encoding="utf-8")

            errors = StringIO()
            with contextlib.redirect_stderr(errors):
                code = run_cli([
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
            event_dir = event_root / "existing-output-run"
            failed = json.loads((event_dir / "000003.json").read_text(encoding="utf-8"))
            self.assertEqual(failed["event_type"], "RUN_FAILED")


    def test_matched_comparison_uses_identical_partitions_and_execution_config(self):
        str02 = STR02Config(
            lookback_changes=3,
            min_impulse_ticks=6.0,
            min_directional_persistence=0.70,
            min_velocity_ticks_per_second=3.0,
            max_spread_ticks=2.0,
            max_intertick_gap_ms=500,
            max_feature_horizon_ms=3_000,
            min_pullback_ticks=2.0,
            max_pullback_ticks=8.0,
            resume_ticks=2.0,
            setup_max_age_ms=3_000,
        )
        report = build_matched_strategy_comparison_report(
            make_ticks(),
            costs=make_costs(),
            str02_config=str02,
            str03_config=make_strategy(),
            replay_config=make_replay(),
            train_fraction=0.50,
            validation_fraction=0.20,
            embargo_ms=200,
            experiment_id="matched-run-001",
            source_commit="b" * 40,
            dataset_sha256="c" * 64,
            cost_model_sha256="d" * 64,
            config_sha256="e" * 64,
        )
        self.assertEqual(
            report["comparison_id"],
            "STR-02-v0.1.6-vs-STR-03-v0.1.0",
        )
        for partition in ("train", "validation", "test"):
            item = report["partitions"][partition]
            self.assertEqual(item["STR-02"]["quote_count"], item["STR-03"]["quote_count"])
            self.assertEqual(
                item["STR-02"]["range_start_time_msc"],
                item["STR-03"]["range_start_time_msc"],
            )
            self.assertEqual(
                item["STR-02"]["range_end_time_msc"],
                item["STR-03"]["range_end_time_msc"],
            )
            self.assertIn("net_profit_currency", item["delta_STR03_minus_STR02"])
        self.assertEqual(report["matched_replay_config"]["volume_lots"], 0.1)
        self.assertEqual(report["matched_replay_config"]["initial_stop_ticks"], 10.0)
        self.assertEqual(report["matched_replay_config"]["entry_cooldown_ms"], 0)


if __name__ == "__main__":
    unittest.main()