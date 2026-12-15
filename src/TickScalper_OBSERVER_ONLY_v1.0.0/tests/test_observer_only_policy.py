import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "MQL5" / "Experts" / "TickScalperObserverOnlyEA.mq5"
TEXT = SOURCE.read_text(encoding="utf-8")


class ObserverOnlyPolicyTests(unittest.TestCase):
    def test_source_is_standalone_and_has_no_trade_interface(self):
        self.assertNotIn("#include", TEXT)
        forbidden = (
            "OrderSend", "OrderSendAsync", "OrderCheck", "MqlTradeRequest",
            "MqlTradeResult", "TRADE_ACTION_", "CTrade", "PositionModify",
            "PositionClose", "OrderDelete", "OrderSend"
        )
        for token in forbidden:
            with self.subTest(token=token):
                self.assertNotIn(token, TEXT)

    def test_broker_and_account_are_pinned_to_current_demo_environment(self):
        self.assertIn('InpExpectedCompany = "Tickmill Ltd"', TEXT)
        self.assertIn('InpExpectedServer = "Tickmill-Demo"', TEXT)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", TEXT)

    def test_both_observation_symbols_are_supported(self):
        self.assertIn('StringFind(symbol,"EURUSD")==0', TEXT)
        self.assertIn('StringFind(symbol,"XAUUSD")==0', TEXT)

    def test_copy_ticks_comparison_records_both_live_snapshots(self):
        self.assertIn("CopyTicksRange(_Symbol,history,COPY_TICKS_ALL", TEXT)
        self.assertIn("SameQuote(last_history,before)", TEXT)
        self.assertIn("SameQuote(last_history,after)", TEXT)
        self.assertIn("HISTORY_BEHIND_STABLE_LIVE_QUOTE", TEXT)
        self.assertIn("LIVE_QUOTE_CHANGED_DURING_COPY", TEXT)

    def test_output_has_sample_and_callback_streams(self):
        self.assertIn("_samples.csv", TEXT)
        self.assertIn("_callbacks.csv", TEXT)
        self.assertIn("on_tick_callbacks_since_sample", TEXT)
        self.assertIn("history_lag_ms", TEXT)
        self.assertIn("spread_points", TEXT)
        self.assertIn("symbol_synchronized", TEXT)

    def test_observer_does_not_require_trading_permissions(self):
        self.assertIn("TERMINAL_TRADE_ALLOWED", TEXT)
        self.assertIn("MQL_TRADE_ALLOWED", TEXT)
        self.assertIn("ACCOUNT_TRADE_ALLOWED", TEXT)
        self.assertIn("metadata and are not used by this program", TEXT)
        self.assertNotRegex(TEXT, re.compile(r"if\s*\(\s*!\s*TerminalInfoInteger\s*\(\s*TERMINAL_TRADE_ALLOWED", re.I))


if __name__ == "__main__":
    unittest.main()
