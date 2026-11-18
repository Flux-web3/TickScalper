import importlib.util
import unittest
from pathlib import Path

MODULE_PATH = Path(__file__).resolve().parents[1] / "Tools" / "parse_tester_journal.py"
SPEC = importlib.util.spec_from_file_location("parse_tester_journal", MODULE_PATH)
MODULE = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(MODULE)


class JournalParserTests(unittest.TestCase):
    def test_calculates_run_level_minute_share_and_ignores_daily_duplicates(self):
        sample = """
Core 1 EURUSD : real ticks begin from 2026.05.04 00:00:00
Core 1 EURUSD : 2026.05.25 23:59 - real ticks discarded for 1197 minutes out of 1230 total minute bars within a day
Core 1 EURUSD : 2026.05.25 23:59 - 182597 tick prices mismatch for 1197 minute bars
Core 1 EURUSD : 2026.05.25 00:00 - 2026.07.10 00:00 real ticks absent for 62 minutes of 46252 total minute bars, every tick generation used
Core 1 EURUSD : 2026.05.25 00:00 - 2026.07.10 00:00 real ticks discarded for 33584 minutes of 46252 total minute bars, every tick generation used
Tester EURUSD: ticks data begins from 2026.03.30 00:00
"""
        result = MODULE.parse_journal(sample, symbol="EURUSD", single_run_confirmed=True)
        self.assertEqual(result["coverage_status"], "CALCULATED_FROM_RUN_SUMMARY_LINES")
        self.assertEqual(result["total_minute_bars"], 46252)
        self.assertEqual(result["generated_tick_minutes"], 33646)
        self.assertEqual(result["accepted_real_tick_minutes"], 12606)
        self.assertAlmostEqual(result["accepted_real_tick_minute_share"], 12606 / 46252)
        self.assertEqual(result["history_ticks_data_begins_from"], "2026.03.30 00:00")
        self.assertEqual(result["agent_real_ticks_begin_from"], "2026.05.04 00:00:00")
        self.assertEqual(len(result["daily_diagnostics"]), 1)

    def test_does_not_assume_missing_category_is_zero_by_default(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD : real ticks discarded for 100 minutes of 1000 total minute bars, every tick generation used",
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "ABSENT_MINUTE_SUMMARY_NOT_REPORTED")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_explicit_zero_assumption_is_marked(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD : real ticks discarded for 100 minutes of 1000 total minute bars, every tick generation used",
            symbol="EURUSD",
            assume_unreported_zero=True,
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "CALCULATED_WITH_OPERATOR_ASSUMPTION")
        self.assertEqual(result["real_ticks_absent_minutes"], 0)
        self.assertEqual(result["accepted_real_tick_minutes"], 900)

    def test_no_run_level_classification_is_not_reported_as_zero(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD : history synchronized from 2026.01.01 to 2026.10.01",
            symbol="EURUSD",
        )
        self.assertEqual(result["coverage_status"], "NO_RUN_LEVEL_TICK_CLASSIFICATION_FOUND")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_conflicting_totals_are_not_calculated(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD : real ticks absent for 10 minutes of 1000 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks absent for 20 minutes of 1000 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks discarded for 30 minutes of 1000 total minute bars, every tick generation used",
            symbol="EURUSD",
        )
        self.assertEqual(result["coverage_status"], "CONFLICTING_JOURNAL_TOTALS")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_symbol_filter_excludes_other_symbols(self):
        result = MODULE.parse_journal(
            "Core 1 XAUUSD : real ticks absent for 10 minutes of 1000 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks absent for 20 minutes of 1000 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks discarded for 30 minutes of 1000 total minute bars, every tick generation used",
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["real_ticks_absent_minutes"], 20)
        self.assertEqual(result["real_ticks_discarded_minutes"], 30)

    def test_exact_symbol_filter_does_not_include_suffixed_symbol(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD.a : real ticks absent for 5 minutes of 100 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used",
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["real_ticks_absent_minutes"], 10)
        self.assertEqual(result["real_ticks_discarded_minutes"], 20)

    def test_exact_suffixed_symbol_filter(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used\n"
            "Core 1 EURUSD.a : real ticks absent for 5 minutes of 100 total minute bars, every tick generation used\n"
            "Core 1 EURUSD.a : real ticks discarded for 15 minutes of 100 total minute bars, every tick generation used",
            symbol="EURUSD.a",
            single_run_confirmed=True,
        )
        self.assertEqual(result["real_ticks_absent_minutes"], 5)
        self.assertEqual(result["real_ticks_discarded_minutes"], 15)

    def test_multi_symbol_journal_requires_exact_symbol_filter(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
Core 2 XAUUSD : real ticks absent for 5 minutes of 100 total minute bars, every tick generation used
Core 2 XAUUSD : real ticks discarded for 15 minutes of 100 total minute bars, every tick generation used
"""
        result = MODULE.parse_journal(sample)
        self.assertEqual(result["coverage_status"], "MULTIPLE_SYMBOLS_REQUIRE_FILTER")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_journal_utf16le_bom_decodes_and_parses(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        raw = bytes.fromhex("fffe") + sample.encode("utf-16-le")
        decoded, encoding = MODULE.decode_journal_bytes(raw)
        self.assertEqual(encoding, "utf-16")
        result = MODULE.parse_journal(
            decoded,
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "CALCULATED_FROM_RUN_SUMMARY_LINES")
        self.assertEqual(result["accepted_real_tick_minutes"], 70)

    def test_journal_utf16be_bom_decodes_and_parses(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        raw = bytes.fromhex("feff") + sample.encode("utf-16-be")
        decoded, encoding = MODULE.decode_journal_bytes(raw)
        self.assertEqual(encoding, "utf-16")
        result = MODULE.parse_journal(
            decoded,
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "CALCULATED_FROM_RUN_SUMMARY_LINES")
        self.assertEqual(result["accepted_real_tick_minutes"], 70)

    def test_journal_utf8_bom_decodes_and_parses(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        raw = bytes.fromhex("efbbbf") + sample.encode("utf-8")
        decoded, encoding = MODULE.decode_journal_bytes(raw)
        self.assertEqual(encoding, "utf-8-sig")
        result = MODULE.parse_journal(
            decoded,
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "CALCULATED_FROM_RUN_SUMMARY_LINES")
        self.assertEqual(result["accepted_real_tick_minutes"], 70)

    def test_journal_cp1252_fallback_decodes_ansi_diagnostics(self):
        diagnostic = "Broker label: Café"
        raw = diagnostic.encode("cp1252")
        decoded, encoding = MODULE.decode_journal_bytes(raw)
        self.assertEqual(encoding, "cp1252")
        self.assertIn("Café", decoded)

    def test_journal_utf16le_without_bom_decodes_and_parses(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        raw = sample.encode("utf-16-le")
        decoded, encoding = MODULE.decode_journal_bytes(raw)
        self.assertEqual(encoding, "utf-16-le")
        result = MODULE.parse_journal(
            decoded,
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "CALCULATED_FROM_RUN_SUMMARY_LINES")
        self.assertEqual(result["accepted_real_tick_minutes"], 70)

    def test_coverage_requires_explicit_single_run_confirmation(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        unconfirmed = MODULE.parse_journal(sample, symbol="EURUSD")
        self.assertEqual(unconfirmed["coverage_status"], "SINGLE_RUN_CONFIRMATION_REQUIRED")
        self.assertIsNone(unconfirmed["accepted_real_tick_minute_share"])

        confirmed = MODULE.parse_journal(sample, symbol="EURUSD", single_run_confirmed=True)
        self.assertEqual(confirmed["coverage_status"], "CALCULATED_FROM_RUN_SUMMARY_LINES")
        self.assertEqual(confirmed["accepted_real_tick_minutes"], 70)

    def test_requested_symbol_not_present_fails_closed(self):
        sample = """Core 1 EURUSD.a : real ticks absent for 5 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD.a : real ticks discarded for 10 minutes of 100 total minute bars, every tick generation used
"""
        result = MODULE.parse_journal(
            sample,
            symbol="EURUSD",
            single_run_confirmed=True,
        )
        self.assertEqual(result["coverage_status"], "REQUESTED_SYMBOL_NOT_FOUND")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_unlabelled_journal_requires_explicit_symbol(self):
        sample = """real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        result = MODULE.parse_journal(sample)
        self.assertEqual(result["coverage_status"], "SYMBOL_NOT_IDENTIFIABLE_REQUIRE_FILTER")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_repeated_run_summary_lines_fail_closed(self):
        sample = """Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks absent for 10 minutes of 100 total minute bars, every tick generation used
Core 1 EURUSD : real ticks discarded for 20 minutes of 100 total minute bars, every tick generation used
"""
        result = MODULE.parse_journal(sample, symbol="EURUSD")
        self.assertEqual(result["coverage_status"], "REPEATED_RUN_SUMMARY_LINES")
        self.assertIsNone(result["accepted_real_tick_minute_share"])

    def test_invalid_count_totals_fail_closed(self):
        result = MODULE.parse_journal(
            "Core 1 EURUSD : real ticks absent for 700 minutes of 1000 total minute bars, every tick generation used\n"
            "Core 1 EURUSD : real ticks discarded for 400 minutes of 1000 total minute bars, every tick generation used",
            symbol="EURUSD",
        )
        self.assertEqual(result["coverage_status"], "INVALID_JOURNAL_MINUTE_COUNTS")
        self.assertIsNone(result["accepted_real_tick_minute_share"])


if __name__ == "__main__":
    unittest.main()
