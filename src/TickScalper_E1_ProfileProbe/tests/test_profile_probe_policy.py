from pathlib import Path
import re
import unittest

SOURCE = (
    Path(__file__).resolve().parents[1]
    / "MQL5"
    / "Scripts"
    / "TickScalper_E1_BrokerProfileProbe.mq5"
).read_text(encoding="utf-8")


class ProfileProbePolicyTests(unittest.TestCase):
    def test_probe_reports_account_mode_and_permissions(self):
        for token in (
            "ACCOUNT_TRADE_MODE",
            "ACCOUNT_MARGIN_MODE",
            "TERMINAL_CONNECTED",
            "TERMINAL_TRADE_ALLOWED",
            "ACCOUNT_TRADE_ALLOWED",
            "ACCOUNT_TRADE_EXPERT",
        ):
            with self.subTest(token=token):
                self.assertIn(token, SOURCE)

    def test_probe_reports_execution_and_filling_contract(self):
        for token in (
            "SYMBOL_TRADE_EXEMODE",
            "SYMBOL_FILLING_MODE",
            "SYMBOL_ORDER_MODE",
            "SYMBOL_TRADE_STOPS_LEVEL",
            "SYMBOL_TRADE_FREEZE_LEVEL",
            "SYMBOL_TRADE_TICK_SIZE",
            "SYMBOL_VOLUME_MIN",
            "SYMBOL_VOLUME_MAX",
            "SYMBOL_VOLUME_STEP",
        ):
            with self.subTest(token=token):
                self.assertIn(token, SOURCE)

    def test_probe_reports_market_quote_and_contract_metadata(self):
        for token in (
            "SymbolInfoTick",
            "SYMBOL_POINT",
            "SYMBOL_DIGITS",
            "SYMBOL_TRADE_TICK_VALUE",
            "SYMBOL_TRADE_CONTRACT_SIZE",
            "quote_time_msc",
            "spread_points",
        ):
            with self.subTest(token=token):
                self.assertIn(token, SOURCE)

    def test_probe_has_no_order_or_position_mutation_api(self):
        forbidden = re.compile(
            r"\b(OrderCheck|OrderSend|OrderSendAsync|CTrade|"
            r"PositionClose|PositionOpen|PositionModify|PositionDelete|"
            r"OrderDelete|OrderModify|OrderClose|Buy|Sell)\s*\("
        )
        self.assertIsNone(forbidden.search(SOURCE))

    def test_probe_does_not_write_files_or_terminal_global_variables(self):
        forbidden = (
            "FileOpen",
            "FileWrite",
            "FileFlush",
            "GlobalVariableSet",
            "GlobalVariableDel",
            "GlobalVariablesFlush",
        )
        for token in forbidden:
            with self.subTest(token=token):
                self.assertNotIn(token, SOURCE)

    def test_probe_explicitly_declares_read_only_completion(self):
        self.assertIn("TICKSCALPER E1 PROFILE PROBE COMPLETE", SOURCE)
        self.assertIn("no TradeIntent created", SOURCE)
        self.assertIn("no file/global-variable write", SOURCE)


if __name__ == "__main__":
    unittest.main()
