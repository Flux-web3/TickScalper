from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "MQL5" / "Scripts" / "TickScalper_E1_MarketPriceProtectionProbe.mq5").read_text(encoding="utf-8")


class MarketPriceProtectionProbePolicyTests(unittest.TestCase):
    def test_probe_is_versioned_and_targets_exact_symbols(self):
        self.assertIn('#property version   "1.103"', SOURCE)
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
        self.assertIn("request.price=trigger", pending)
        self.assertIn("request.stoplimit=limit_price", pending)
        self.assertIn("request.type_filling=ORDER_FILLING_RETURN", pending)
        self.assertIn("request.type_time=order_time", pending)
        self.assertIn("request.expiration=expiration", pending)

    def test_buy_stoplimit_limit_is_below_trigger(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn(
            "limit_price=RoundDownToTick(trigger-limit_buffer_points*point,tick_size,digits)",
            pending,
        )
        self.assertIn("if(trigger<=tick.ask || limit_price<=0.0 || limit_price>=trigger)", pending)
        self.assertIn("BUY_STOP_LIMIT_GEOMETRY_INVALID", pending)
        self.assertNotIn(
            "limit_price=RoundDownToTick(trigger+limit_buffer_points*point,tick_size,digits)",
            pending,
        )

    def test_sell_stoplimit_limit_is_above_trigger(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn(
            "limit_price=RoundUpToTick(trigger+limit_buffer_points*point,tick_size,digits)",
            pending,
        )
        self.assertIn("if(trigger>=tick.bid || limit_price<=trigger)", pending)
        self.assertIn("SELL_STOP_LIMIT_GEOMETRY_INVALID", pending)
        self.assertNotIn(
            "limit_price=RoundUpToTick(trigger-limit_buffer_points*point,tick_size,digits)",
            pending,
        )

    def test_protective_levels_are_anchored_to_the_limit_price(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn(
            "sl=RoundDownToTick(limit_price-InpStopLossDistancePoints*point",
            pending,
        )
        self.assertIn(
            "tp=RoundUpToTick(limit_price+InpTakeProfitDistancePoints*point",
            pending,
        )
        self.assertIn(
            "sl=RoundUpToTick(limit_price+InpStopLossDistancePoints*point",
            pending,
        )
        self.assertIn(
            "tp=RoundDownToTick(limit_price-InpTakeProfitDistancePoints*point",
            pending,
        )

    def test_trigger_prices_are_on_the_correct_side_of_the_live_quote(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn("trigger=RoundUpToTick(tick.ask+trigger_points*point", pending)
        self.assertIn("trigger=RoundDownToTick(tick.bid-trigger_points*point", pending)
        self.assertIn("trigger<=tick.ask", pending)
        self.assertIn("trigger>=tick.bid", pending)

    def test_request_price_and_stoplimit_are_logged_explicitly(self):
        pending = SOURCE.split("void CheckStopLimit", 1)[1].split("void ProbeSymbol", 1)[0]
        self.assertIn("request.price=trigger;", pending)
        self.assertIn("request.stoplimit=limit_price;", pending)
        self.assertIn("request_price=", pending)
        self.assertIn("request_stoplimit=", pending)

    def test_specified_expiry_input_is_logged_for_reproducibility(self):
        begin = SOURCE.split("void OnStart()", 1)[1]
        self.assertIn("specified_expiry_seconds=", begin)
        self.assertIn("InpSpecifiedExpirySeconds", begin)

    def test_actual_account_values_are_separate_from_ordercheck_projection(self):
        begin = SOURCE.split("void OnStart()", 1)[1]
        self.assertIn("account_balance=", begin)
        self.assertIn("AccountInfoDouble(ACCOUNT_BALANCE)", begin)
        self.assertIn("account_equity=", begin)
        self.assertIn("AccountInfoDouble(ACCOUNT_EQUITY)", begin)
        self.assertIn("account_margin=", begin)
        self.assertIn("AccountInfoDouble(ACCOUNT_MARGIN)", begin)
        self.assertIn("account_free_margin=", begin)
        self.assertIn("AccountInfoDouble(ACCOUNT_MARGIN_FREE)", begin)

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
