import unittest
from pathlib import Path
import re


ROOT = Path(__file__).resolve().parents[3]
SOURCE = ROOT / "src/TickScalper_E0/MQL5/Experts/TickScalper_E0_ExecutionProbe.mq5"
MQL = SOURCE.read_text(encoding="utf-8")


class E0SourcePolicyTests(unittest.TestCase):
    def function_body(self, signature, next_signature=None):
        start = MQL.index(signature)
        end = MQL.index(next_signature, start) if next_signature else len(MQL)
        return MQL[start:end]

    def test_manual_trading_defaults_off(self):
        self.assertRegex(MQL, r"input\s+bool\s+InpEnableManualDemoOrders\s*=\s*false")

    def test_metaeditor_version_uses_market_compatible_format(self):
        self.assertRegex(MQL, r'#property\s+version\s+"\d{1,3}\.\d{3}"')

    def test_expected_broker_server_and_symbol_are_required(self):
        for token in ("InpExpectedCompany", "InpExpectedServer", "InpExpectedSymbol"):
            self.assertIn(token, MQL)
        for reason in ("EXPECTED_COMPANY_NOT_CONFIGURED", "EXPECTED_SERVER_NOT_CONFIGURED",
                       "EXPECTED_SYMBOL_NOT_CONFIGURED", "BROKER_COMPANY_MISMATCH",
                       "BROKER_SERVER_MISMATCH", "CHART_SYMBOL_MISMATCH"):
            self.assertIn(reason, MQL)

    def test_live_accounts_are_rejected(self):
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", MQL)
        self.assertIn("DEMO_ACCOUNT_REQUIRED", MQL)

    def test_hedging_account_required_for_e0(self):
        self.assertIn("ACCOUNT_MARGIN_MODE_RETAIL_HEDGING", MQL)
        self.assertIn("HEDGING_ACCOUNT_REQUIRED", MQL)

    def test_the_sender_is_compiled_out(self):
        self.assertNotRegex(MQL, r"#define\s+E0_RETIRED_SENDER_ENABLED")
        submit = self.function_body("void SubmitManual", "void ReconcileHistory")
        first = submit[submit.index("{"):submit.index("#endif")]
        self.assertRegex(first, r"^\{\s*#ifndef E0_RETIRED_SENDER_ENABLED[\s\S]*return;\s*$")
        before_send = submit[:submit.index("OrderSend(request,result)")]
        self.assertTrue(before_send.rstrip().endswith("#ifdef E0_RETIRED_SENDER_ENABLED\n   call_ok="))

    def test_only_manual_button_path_sends_orders(self):
        self.assertEqual(MQL.count("OrderSend(request,result)"), 1)
        submit = self.function_body("void SubmitManual", "void ReconcileHistory")
        self.assertIn("OrderSend(request,result)", submit)
        on_tick = self.function_body("void OnTick()", "void OnTimer()")
        self.assertNotIn("OrderSend", on_tick)

    def test_order_check_precedes_send(self):
        submit = self.function_body("void SubmitManual", "void ReconcileHistory")
        self.assertLess(submit.index("BuildAndCheckRequest"), submit.index("OrderSend(request,result)"))

    def test_intent_is_written_before_order_send(self):
        submit = self.function_body("void SubmitManual", "void ReconcileHistory")
        self.assertLess(submit.index('Journal("INTENT_DURABLE"'), submit.index("OrderSend(request,result)"))

    def test_send_return_is_not_labelled_as_fill(self):
        self.assertIn("AWAITING_BROKER_DEAL", MQL)
        self.assertIn("Broker deal history is still required", MQL)
        self.assertIn("BROKER_DEAL_RECONCILED", MQL)

    def test_broker_deals_are_read_from_history(self):
        self.assertIn("HistoryDealsTotal()", MQL)
        self.assertIn("HistoryDealGetTicket(i)", MQL)
        self.assertIn("DEAL_ORDER", MQL)
        self.assertIn("DEAL_MAGIC", MQL)
        self.assertIn("DEAL_POSITION_ID", MQL)
        self.assertIn("DEAL_ENTRY_IN", MQL)
        self.assertIn("DEAL_ENTRY_OUT", MQL)

    def test_server_side_stop_is_required_and_read_back(self):
        self.assertIn("request.sl=stop_loss", MQL)
        self.assertIn("PositionGetDouble(POSITION_SL)", MQL)
        self.assertIn("BROKER_POSITION_HAS_NO_SERVER_SIDE_STOP", MQL)

    def test_hard_risk_ceiling_cannot_exceed_two_percent(self):
        self.assertIn("#define E0_HARD_MAX_RISK_PERCENT 2.0", MQL)
        self.assertIn("InpRiskPerTradePercent>E0_HARD_MAX_RISK_PERCENT", MQL)
        self.assertIn("OrderCalcProfit", MQL)

    def test_account_currency_is_pinned_for_cost_reserve(self):
        self.assertIn('InpExpectedAccountCurrency="USD"', MQL)
        self.assertIn("ACCOUNT_CURRENCY)!=InpExpectedAccountCurrency", MQL)

    def test_margin_budget_is_hard_capped_at_thirty_percent(self):
        self.assertIn("#define E0_HARD_MAX_MARGIN_PERCENT 30.0", MQL)
        self.assertIn("InpMaxMarginPercent>E0_HARD_MAX_MARGIN_PERCENT", MQL)
        self.assertIn("OrderCalcMargin", MQL)
        self.assertIn("ACCOUNT_MARGIN_FREE", MQL)
        self.assertIn("ACCOUNT_MARGIN_BUDGET_EXCEEDED", MQL)

    def test_critical_event_journal_failures_halt_the_probe(self):
        for reason in ("SEND_RESULT_JOURNAL_FAILED",
                       "TRADE_TRANSACTION_JOURNAL_FAILED",
                       "POSITION_PROTECTION_JOURNAL_FAILED",
                       "CLOSE_RECONCILIATION_JOURNAL_FAILED"):
            self.assertIn(reason, MQL)

    def test_actual_position_risk_is_recomputed_after_fill(self):
        self.assertIn("POST_FILL_STOP_RISK_RECALCULATION_FAILED", MQL)
        self.assertIn("POST_FILL_RISK_CAP_EXCEEDED", MQL)
        self.assertIn("OrderCalcProfit(calc_side", MQL)

    def test_stop_distance_zero_blocks_orders(self):
        self.assertRegex(MQL, r"input\s+int\s+InpStopLossPoints\s*=\s*0")
        self.assertIn("SERVER_STOP_DISTANCE_REQUIRED", MQL)

    def test_strategy_tester_cannot_submit_demo_probe_orders(self):
        self.assertIn("MQL_TESTER", MQL)
        self.assertIn("STRATEGY_TESTER_NOT_ALLOWED", MQL)

    def test_server_stop_rounding_never_tightens_requested_distance(self):
        self.assertIn("SnapStopPrice", MQL)
        self.assertIn("MathFloor(units+1e-10)", MQL)
        self.assertIn("MathCeil(units-1e-10)", MQL)
        self.assertIn("Round the stop away from entry", MQL)

    def test_spread_and_broker_fill_modes_are_checked(self):
        self.assertIn("SPREAD_LIMIT_OR_INVALID", MQL)
        self.assertIn("SYMBOL_FILLING_FOK", MQL)
        self.assertIn("SYMBOL_FILLING_IOC", MQL)

    def test_partial_fill_and_adverse_deviation_fail_closed(self):
        self.assertIn("PARTIAL_FILL_REQUIRES_OPERATOR_RECONCILIATION", MQL)
        self.assertIn("POST_FILL_ADVERSE_DEVIATION_OVERRUN", MQL)
        self.assertRegex(MQL, r"max_adverse>InpMaxAdverseDeviationPoints")

    def test_closure_requires_entry_exit_reconciliation(self):
        self.assertIn("exit_volume+1e-8>=entry_volume", MQL)
        self.assertIn("CLOSED_CONFIRMED", MQL)
        self.assertIn("BROKER_DEAL_EXISTS_BUT_POSITION_AND_EXIT_HISTORY_DO_NOT_RECONCILE", MQL)

    def test_one_shot_lock_is_persisted(self):
        self.assertIn("GlobalVariableSet(g_lock_key", MQL)
        self.assertIn("GlobalVariablesFlush()", MQL)
        self.assertIn("ONE_SHOT_ALREADY_CONSUMED", MQL)

    def test_restart_lock_fails_closed(self):
        self.assertIn("ONE_SHOT_LOCK_FOUND_RESTART_RECONCILIATION_REQUIRED", MQL)

    def test_no_automatic_retries_or_async_send(self):
        self.assertNotIn("OrderSendAsync", MQL)
        self.assertNotRegex(MQL, r"\bwhile\s*\(")
        self.assertNotIn("Sleep(", MQL)

    def test_no_strategy_is_implemented_in_e0(self):
        tick = self.function_body("void OnTick()", "void OnTimer()")
        self.assertNotRegex(tick, r"BUY|SELL|signal|strategy")
        self.assertNotRegex(MQL, r"TryOpen|EvaluateSignal|TrailingStop")

    def test_trade_journal_does_not_store_account_login(self):
        self.assertNotIn("ACCOUNT_LOGIN", MQL)
        self.assertIn("server_time", MQL)
        self.assertIn("deal_ticket", MQL)

    def test_exit_deals_are_joined_by_position_identifier_not_magic(self):
        reconcile = self.function_body("void ReconcileHistory()", "void OnTick()")
        marker = "Pass 2: all exits for the identified position are included"
        self.assertIn(marker, reconcile)
        exit_scan = reconcile[reconcile.index(marker):]
        self.assertIn("DEAL_POSITION_ID", exit_scan)
        self.assertIn("DEAL_ENTRY_OUT || entry==DEAL_ENTRY_OUT_BY", exit_scan)
        executable_exit_scan = re.sub(r"//.*", "", exit_scan)
        self.assertNotIn("DEAL_MAGIC", executable_exit_scan)

    def test_request_time_is_persisted_and_used_after_restart(self):
        self.assertIn("g_time_key", MQL)
        self.assertIn("GlobalVariableSet(g_time_key", MQL)
        self.assertIn("GlobalVariableGet(g_time_key)", MQL)
        self.assertIn("HistorySelect(history_from,now+60)", MQL)
        self.assertIn("g_request_time-60", MQL)


if __name__ == "__main__":
    unittest.main()
