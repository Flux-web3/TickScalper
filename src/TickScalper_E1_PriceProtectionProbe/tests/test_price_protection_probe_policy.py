from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "MQL5" / "Scripts" / "TickScalper_E1_MarketPriceProtectionProbe.mq5").read_text(encoding="utf-8")


class MarketPriceProtectionProbePolicyTests(unittest.TestCase):
    def test_probe_is_versioned_and_targets_exact_symbols(self):
        self.assertIn('#property version   "1.100"', SOURCE)
        self.assertIn('input string InpEURUSDSymbol="EURUSD";', SOURCE)
        self.assertIn('input string InpXAUUSDSymbol="XAUUSD";', SOURCE)

    def test_probe_uses_ordercheck_but_never_submits_or_mutates_orders(self):
        self.assertIn("OrderCheck(request,check)", SOURCE)
        for forbidden in (
            "OrderSend(", "OrderSendAsync(", "OrderDelete(", "OrderModify(",
            "PositionClose(", "PositionOpen(", "CTrade", "FileOpen(",
            "FileWrite(", "FileWriteString(", "GlobalVariableSet(",
            "GlobalVariableDel("
        ):
            self.assertNotIn(forbidden, SOURCE)

    def test_market_ioc_is_explicitly_classified_as_unbounded(self):
        market = SOURCE.split("void CheckMarketIOC", 1)[1].split("bool SelectFiniteExpiry", 1)[0]
        self.assertIn("TRADE_ACTION_DEAL", market)
        self.assertIn("ORDER_FILLING_IOC", market)
        self.assertIn("price_field=0 price_ceiling=NONE", market)
        self.assertIn("COMPATIBILITY_ONLY_NOT_APPROVED_FOR_E1", market)

    def test_stoplimit_requests_use_pending_action_and_return_fill(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn("TRADE_ACTION_PENDING", pending)
        self.assertIn("ORDER_TYPE_BUY_STOP_LIMIT", pending)
        self.assertIn("ORDER_TYPE_SELL_STOP_LIMIT", pending)
        self.assertIn("request.stoplimit=limit_price", pending)
        self.assertIn("request.type_filling=ORDER_FILLING_RETURN", pending)
        self.assertIn("request.type_time=order_time", pending)
        self.assertIn("request.expiration=expiration", pending)

    def test_buy_and_sell_limit_geometry_are_bounded_and_opposite(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn("limit_price<=trigger", pending)
        self.assertIn("limit_price>=trigger", pending)
        self.assertIn("trigger+limit_buffer_points*point", pending)
        self.assertIn("trigger-limit_buffer_points*point", pending)
        self.assertIn("sl=RoundDownToTick(limit_price-InpStopLossDistancePoints*point", pending)
        self.assertIn("sl=RoundUpToTick(limit_price+InpStopLossDistancePoints*point", pending)

    def test_finite_expiration_is_required_and_reported(self):
        expiry = SOURCE.split("bool SelectFiniteExpiry", 1)[1].split("void CheckStopLimit", 1)[0]
        self.assertIn("SYMBOL_EXPIRATION_SPECIFIED", expiry)
        self.assertIn("SYMBOL_EXPIRATION_DAY", expiry)
        self.assertNotIn("ORDER_TIME_GTC", expiry)
        self.assertIn("NO_FINITE_EXPIRATION_MODE_SUPPORTED", expiry)

    def test_quote_freshness_uses_matching_second_resolution_clocks(self):
        quote = SOURCE.split("bool CheckFreshQuote", 1)[1].split("bool ValidProbeVolume", 1)[0]
        self.assertIn("tick.time_msc<=0", quote)
        self.assertIn("long server_now_seconds=(long)TimeTradeServer();", quote)
        self.assertIn("long quote_time_seconds=(long)tick.time;", quote)
        self.assertIn("age_seconds_floor < -1", quote)
        self.assertIn("age_seconds_floor >= (long)InpMaxQuoteAgeSeconds", quote)
        self.assertNotIn("TimeTradeServer()*1000", quote)
        self.assertIn("SYMBOL_TRADE_TICK_SIZE", quote)
        self.assertIn("tick.ask<tick.bid", quote)

    def test_probe_outputs_no_order_side_effect_contract(self):
        for token in (
            "OrderCheck_calls_only=true", "no_order_send=true",
            "no_pending_order_created=true", "no_order_modify_or_delete=true",
            "no_position_modify_or_close=true",
            "no_file_or_terminal_global_variable_write=true"
        ):
            self.assertIn(token, SOURCE)

    def test_uses_broker_expiration_flags_and_stoplimit_permissions(self):
        self.assertIn("SYMBOL_EXPIRATION_MODE", SOURCE)
        self.assertIn("SYMBOL_ORDER_STOP_LIMIT", SOURCE)
        self.assertIn("SYMBOL_FILLING_IOC", SOURCE)
        self.assertIn("SYMBOL_TRADE_EXECUTION_MARKET", SOURCE)


if __name__ == "__main__":
    unittest.main()
