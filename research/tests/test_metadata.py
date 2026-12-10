from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from tickscalper_research.costs import CostModel
from tickscalper_research.dataset import QuoteTick
from tickscalper_research.metadata import (
    load_mt5_export_metadata,
    verify_mt5_export_metadata,
)


def ticks() -> tuple[QuoteTick, ...]:
    return (
        QuoteTick(10_000, 0, 1.1000, 1.1001, 0.0, 0, 0.0, 3),
        QuoteTick(10_000, 1, 1.1000, 1.1001, 0.0, 0, 0.0, 3),
        QuoteTick(10_100, 2, 1.1001, 1.1002, 0.0, 0, 0.0, 3),
    )


def metadata_payload() -> dict:
    return {
        "schema_version": "1.0",
        "exporter_version": "1.1.0",
        "exporter_source_commit": "b" * 40,
        "exporter_ex5_sha256": "c" * 64,
        "broker_company": "Tickmill Group",
        "broker_server": "Tickmill-Demo",
        "account_currency": "USD",
        "instrument": "EURUSD",
        "timestamp_unit": "unix_epoch_milliseconds_utc",
        "from_utc_epoch_ms": 10_000,
        "to_utc_epoch_ms": 10_100,
        "first_tick_time_msc": 10_000,
        "last_tick_time_msc": 10_100,
        "record_count": 3,
        "copy_mode": "COPY_TICKS_ALL",
        "same_millisecond_records_preserved": True,
        "trade_tick_size": 0.0001,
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


def cost_model(**overrides) -> CostModel:
    values = {
        "broker": "Tickmill",
        "server": "Tickmill-Demo",
        "symbol": "EURUSD",
        "account_currency": "USD",
        "execution_price_mode": "bid_ask",
        "tick_size": 0.0001,
        "tick_value_per_lot": 10.0,
        "commission_per_lot_per_side": 1.0,
        "other_fees_per_lot_per_side": 0.0,
        "slippage_ticks_per_side": 0.5,
        "swap_long_per_lot_per_day": 0.0,
        "swap_short_per_lot_per_day": 0.0,
        "captured_at_utc": "2026-12-10T00:00:00Z",
        "source_evidence_sha256": "a" * 64,
    }
    values.update(overrides)
    return CostModel(**values)


class MT5MetadataTests(unittest.TestCase):
    def write_metadata(self, root: Path, payload: dict | None = None) -> Path:
        path = root / "quotes.meta.json"
        path.write_text(json.dumps(payload or metadata_payload()), encoding="utf-8")
        return path

    def test_valid_metadata_loads_and_matches_quote_data_and_cost_model(self):
        with tempfile.TemporaryDirectory() as directory:
            metadata = load_mt5_export_metadata(self.write_metadata(Path(directory)))
            verify_mt5_export_metadata(ticks(), metadata, cost_model())
            self.assertEqual(metadata.record_count, 3)
            self.assertEqual(metadata.first_tick_time_msc, 10_000)

    def test_metadata_rejects_missing_or_extra_fields(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = metadata_payload()
            del payload["trade_tick_size"]
            with self.assertRaisesRegex(ValueError, "fields mismatch"):
                load_mt5_export_metadata(self.write_metadata(Path(directory), payload))

            payload = metadata_payload()
            payload["unreviewed_field"] = 1
            with self.assertRaisesRegex(ValueError, "fields mismatch"):
                load_mt5_export_metadata(self.write_metadata(Path(directory), payload))

    def test_metadata_rejects_boolean_integer_and_false_same_millisecond_flag(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = metadata_payload()
            payload["record_count"] = True
            with self.assertRaisesRegex(ValueError, "record_count must be an integer"):
                load_mt5_export_metadata(self.write_metadata(Path(directory), payload))

            payload = metadata_payload()
            payload["same_millisecond_records_preserved"] = False
            with self.assertRaisesRegex(ValueError, "preservation"):
                load_mt5_export_metadata(self.write_metadata(Path(directory), payload))


    def test_metadata_rejects_invalid_exporter_source_and_binary_hashes(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = metadata_payload()
            payload["exporter_source_commit"] = "not-a-commit"
            with self.assertRaisesRegex(ValueError, "exporter_source_commit"):
                load_mt5_export_metadata(self.write_metadata(Path(directory), payload))

            payload = metadata_payload()
            payload["exporter_ex5_sha256"] = "bad-hash"
            with self.assertRaisesRegex(ValueError, "exporter_ex5_sha256"):
                load_mt5_export_metadata(self.write_metadata(Path(directory), payload))

    def test_metadata_must_match_broker_symbol_currency_and_tick_spec(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = metadata_payload()
            payload["instrument"] = "XAUUSD"
            metadata = load_mt5_export_metadata(self.write_metadata(Path(directory), payload))
            with self.assertRaisesRegex(ValueError, "instrument does not match"):
                verify_mt5_export_metadata(ticks(), metadata, cost_model())

            payload = metadata_payload()
            payload["tick_value_per_lot"] = 9.0
            metadata = load_mt5_export_metadata(self.write_metadata(Path(directory), payload))
            with self.assertRaisesRegex(ValueError, "tick_value_per_lot"):
                verify_mt5_export_metadata(ticks(), metadata, cost_model())

    def test_metadata_must_match_record_count_and_actual_time_range(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = metadata_payload()
            payload["record_count"] = 2
            metadata = load_mt5_export_metadata(self.write_metadata(Path(directory), payload))
            with self.assertRaisesRegex(ValueError, "record_count"):
                verify_mt5_export_metadata(ticks(), metadata, cost_model())

            payload = metadata_payload()
            payload["first_tick_time_msc"] = 10_001
            metadata = load_mt5_export_metadata(self.write_metadata(Path(directory), payload))
            with self.assertRaisesRegex(ValueError, "first_tick_time_msc"):
                verify_mt5_export_metadata(ticks(), metadata, cost_model())

    def test_non_tickmill_server_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            payload = metadata_payload()
            payload["broker_server"] = "Other-Demo"
            metadata = load_mt5_export_metadata(self.write_metadata(Path(directory), payload))
            with self.assertRaisesRegex(ValueError, "Tickmill-Demo"):
                verify_mt5_export_metadata(ticks(), metadata, cost_model())


if __name__ == "__main__":
    unittest.main()