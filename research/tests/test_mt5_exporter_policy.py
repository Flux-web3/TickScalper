from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
EXPORTER = ROOT / "research" / "mt5" / "Scripts" / "ExportTickscalperTickHistory.mq5"


class ReadOnlyMT5ExporterPolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = EXPORTER.read_text(encoding="utf-8")

    def test_exporter_is_a_script_and_uses_complete_tick_history(self):
        self.assertIn("#property script_show_inputs", self.source)
        self.assertIn("CopyTicksRange(g_symbol,ticks,COPY_TICKS_ALL", self.source)
        self.assertIn("InpFromUtcEpochMs", self.source)
        self.assertIn("InpExporterSourceCommit", self.source)
        self.assertIn("InpExporterEx5Sha256", self.source)
        self.assertIn("exporter_source_commit", self.source)
        self.assertIn("exporter_ex5_sha256", self.source)
        self.assertIn("IsLowerHex(InpExporterSourceCommit,40)", self.source)
        self.assertIn("IsLowerHex(InpExporterEx5Sha256,64)", self.source)
        self.assertIn("InpToUtcEpochMs", self.source)
        self.assertIn('"time_msc","sequence","bid","ask","last","volume","volume_real","flags"', self.source)

    def test_same_millisecond_records_are_preserved_with_disjoint_ranges(self):
        self.assertIn("midpoint+1", self.source)
        self.assertIn("same-ms quote", self.source)
        self.assertIn("group and cannot duplicate records", self.source)
        self.assertIn("sequence++", self.source)
        self.assertIn("same_millisecond_records_preserved", self.source)

    def test_exporter_fails_closed_on_synchronization_and_buffer_uncertainty(self):
        self.assertIn("ERR_HISTORY_TIMEOUT", self.source)
        self.assertIn("ERR_HISTORY_SMALL_BUFFER", self.source)
        self.assertIn("one-millisecond range is still buffer-saturated", self.source)
        self.assertIn("No final dataset was published", self.source)

    def test_exporter_never_overwrites_and_publishes_only_complete_outputs(self):
        self.assertIn("FileIsExist(g_csv_final)", self.source)
        self.assertIn("FileIsExist(g_meta_final)", self.source)
        self.assertIn("FileMove(g_meta_partial,0,g_meta_final,0)", self.source)
        self.assertIn("FileMove(g_csv_partial,0,g_csv_final,0)", self.source)

    def test_exporter_is_tickmill_demo_only_and_has_no_order_or_position_api(self):
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", self.source)
        self.assertIn('server!="Tickmill-Demo"', self.source)
        self.assertNotIn("#include <Trade", self.source)
        self.assertNotIn("ACCOUNT_LOGIN", self.source)
        self.assertNotRegex(
            self.source,
            re.compile(r"\b(OrderSend|OrderSendAsync|CTrade|PositionOpen|PositionClose|OrderDelete|OrderModify)\s*\("),
        )


if __name__ == "__main__":
    unittest.main()