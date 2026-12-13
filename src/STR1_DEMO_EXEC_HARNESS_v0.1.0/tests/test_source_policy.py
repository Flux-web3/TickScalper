from pathlib import Path
import unittest

SOURCE = (Path(__file__).resolve().parents[1] / "MQL5" / "Experts" / "STR1_DemoExecutionHarness.mq5").read_text(encoding="utf-8")


class HarnessSourcePolicyTests(unittest.TestCase):
    def test_strict_and_demo_only_guards_exist(self):
        self.assertIn("#property strict", SOURCE)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", SOURCE)
        self.assertIn('InpExpectedServer!="Tickmill-Demo"', SOURCE)
        self.assertIn("MQLInfoInteger(MQL_TESTER)", SOURCE)

    def test_order_is_unarmed_by_default_and_requires_token(self):
        self.assertIn("input bool InpArmExecution=false;", SOURCE)
        self.assertIn("InpArmToken!=ExpectedArmToken()", SOURCE)
        self.assertIn("ARM_STR1_DEMO_", SOURCE)

    def test_account_access_uses_local_signed_license_and_no_embedded_login_list(self):
        self.assertIn("input long InpAccountLoginConfirmation=0;", SOURCE)
        self.assertIn('#include <STR1/Access/STR1_LocalLicense.mqh>', SOURCE)
        self.assertIn('STR1_LocalLicenseInitialize(InpAccountLoginConfirmation,"E0_TEST",reason)', SOURCE)
        self.assertIn("STR1_LocalLicenseRefresh(license_reason)", SOURCE)
        self.assertIn("STR1_LocalLicenseIsActive()", SOURCE)
        self.assertIn("STR1_LICENSE_PAYLOAD_PATH", (Path(__file__).resolve().parents[2] / "STR1_INTEGRATED_DEMO_EA_v0.1.0" / "MQL5" / "Include" / "STR1" / "Access" / "STR1_LocalLicense.mqh").read_text(encoding="utf-8"))
        for login in ("25397846", "25397488", "25397487", "25397446", "25398651", "25399329", "25399270"):
            self.assertNotIn(login, SOURCE)

    def test_run_identity_and_symbol_are_mandatory(self):
        self.assertIn("ValidRunId(InpTesterId)", SOURCE)
        self.assertIn("ValidRunId(InpRunId)", SOURCE)
        self.assertIn("InpExpectedSymbol==", SOURCE)
        self.assertIn("InpMagicNumber==0", SOURCE)
        self.assertIn('EXEC_FOLDER+"\\\\T_"+InpTesterId', SOURCE)

    def test_risk_budget_and_volume_are_bounded(self):
        self.assertIn("#define STR1_HARD_MAX_RISK_PERCENT 2.0", SOURCE)
        self.assertIn("InpRiskPercentPerTrade<=0.0", SOURCE)
        self.assertIn("InpRiskPercentPerTrade>STR1_HARD_MAX_RISK_PERCENT", SOURCE)
        self.assertIn("InpMaxVolumeLots>0.01", SOURCE)
        self.assertIn("MathFloor(candidate/vstep", SOURCE)
        self.assertIn("OrderCalcProfit", SOURCE)

    def test_margin_is_calculated_and_capped(self):
        self.assertIn("OrderCalcMargin", SOURCE)
        self.assertIn("InpMaxMarginUsePercent=2.0", SOURCE)
        self.assertIn("InpMaxMarginUsePercent>2.0", SOURCE)

    def test_initial_server_stop_is_in_the_request(self):
        self.assertIn("request.sl=sl", SOURCE)
        self.assertIn("TRADE_ACTION_DEAL", SOURCE)
        self.assertIn("SYMBOL_TRADE_STOPS_LEVEL", SOURCE)
        self.assertIn("tick.bid-InpStopDistancePoints*point", SOURCE)
        self.assertIn("tick.ask+InpStopDistancePoints*point", SOURCE)

    def test_request_is_prechecked_and_submitted_once(self):
        self.assertIn("OrderCheck(request,check)", SOURCE)
        self.assertIn("check.retcode!=0", SOURCE)
        self.assertIn("OrderSend(request,result)", SOURCE)
        self.assertEqual(SOURCE.count("OrderSend(request,result)"), 1)
        self.assertIn("g_order_attempted=true", SOURCE)
        self.assertNotIn("OrderSendAsync", SOURCE)

    def test_armed_execution_requires_confirmed_cost_model(self):
        validator=SOURCE.split("bool ValidateInputs",1)[1].split("bool ExistingExposure",1)[0]
        self.assertIn("InpCostModelConfirmed=false", SOURCE)
        self.assertIn("if(!InpCostModelConfirmed)", validator)
        self.assertLess(validator.index("if(!InpArmExecution)"),validator.index("if(!InpCostModelConfirmed)"))
        self.assertIn("InpRoundTurnCommissionReservePerLot", SOURCE)
        self.assertIn("InpSlippageReservePerLot", SOURCE)

    def test_unarmed_preflight_does_not_require_trade_risk_inputs(self):
        validator=SOURCE.split("bool ValidateInputs",1)[1].split("bool ExistingExposure",1)[0]
        unarmed=validator.index("if(!InpArmExecution)")
        risk=validator.index("InpRiskPercentPerTrade")
        self.assertLess(unarmed,risk)
        self.assertIn("return true;",validator[unarmed:unarmed+80])
        self.assertIn("SYMBOL_TRADE_TICK_SIZE",validator)

    def test_unarmed_preflight_does_not_require_magic_number(self):
        validator=SOURCE.split("bool ValidateInputs",1)[1].split("bool ExistingExposure",1)[0]
        self.assertIn("InpArmExecution && InpMagicNumber==0",validator)
        self.assertIn("NONZERO_MAGIC_REQUIRED_FOR_ARMED_EXECUTION",validator)
        unarmed_index=validator.index("if(!InpArmExecution)")
        risk_index=validator.index("InpRiskPercentPerTrade")
        unarmed_branch=validator[unarmed_index: risk_index]
        self.assertIn("return true;",unarmed_branch)
        self.assertLess(unarmed_index,risk_index)

    def test_cTrade_close_uses_the_same_verified_fok_policy(self):
        init=SOURCE.split("int OnInit()",1)[1].split("void OnTick()",1)[0]
        self.assertIn("if(InpArmExecution)",init)
        self.assertIn("g_trade.SetTypeFilling(close_filling)",init)
        self.assertNotIn("SetTypeFillingBySymbol",SOURCE)

    def test_nonfinite_cost_and_margin_inputs_fail_closed(self):
        self.assertIn("MathIsValidNumber(InpRoundTurnCommissionReservePerLot)", SOURCE)
        self.assertIn("MathIsValidNumber(InpSlippageReservePerLot)", SOURCE)
        self.assertIn("MathIsValidNumber(InpMaxMarginUsePercent)", SOURCE)
        self.assertIn("MathIsValidNumber(tick_size)", SOURCE)

    def test_exclusive_symbol_lock_and_run_consumption_exist(self):
        self.assertIn("g_symbol_lock=FileOpen", SOURCE)
        self.assertIn("ACTIVE_", SOURCE)
        self.assertIn("CONSUMED.lock", SOURCE)
        self.assertIn("another harness may already own this symbol lock", SOURCE)

    def test_both_project_instruments_and_suffixes_are_supported(self):
        self.assertIn('StringFind(symbol,"EURUSD")==0', SOURCE)
        self.assertIn('StringFind(symbol,"XAUUSD")==0', SOURCE)
        self.assertIn("ONLY_EURUSD_OR_XAUUSD_SUPPORTED", SOURCE)
        self.assertNotIn('StringFind(symbol,"ZAUUSD")==0', SOURCE)

    def test_existing_symbol_exposure_blocks_entry(self):
        self.assertIn("EXISTING_POSITION_ON_SYMBOL", SOURCE)
        self.assertIn("EXISTING_PENDING_ORDER_ON_SYMBOL", SOURCE)

    def test_position_and_order_enumeration_failures_block_entry(self):
        exposure = SOURCE.split("bool ExistingExposure", 1)[1].split("bool TradePermissions", 1)[0]
        self.assertIn("POSITION_ENUMERATION_FAILED_FAIL_CLOSED", exposure)
        self.assertIn("ORDER_ENUMERATION_FAILED_FAIL_CLOSED", exposure)
        self.assertIn("if(ticket==0)", exposure)
        pending = SOURCE.split("bool HasPendingOrderOnSymbol()", 1)[1].split("bool ReconcileClosedPositionHistory", 1)[0]
        self.assertIn("if(ticket==0)", pending)
        self.assertIn("return true;", pending)

    def test_unknown_request_is_reconciled_not_retried(self):
        self.assertIn("REQUEST_SENT_RECONCILIATION_REQUIRED", SOURCE)
        self.assertIn("No automatic entry retry.", SOURCE)
        self.assertIn("REQUEST_RECONCILIATION_REQUIRED", SOURCE)

    def test_position_stop_is_verified_and_close_is_bounded(self):
        self.assertIn("POSITION_AND_SERVER_SL_CONFIRMED", SOURCE)
        self.assertIn("PositionClose(g_position_ticket", SOURCE)
        self.assertIn("InpMaxCloseAttempts", SOURCE)
        self.assertIn("MANUAL_INTERVENTION_REQUIRED", SOURCE)

    def test_pending_close_is_not_retried_and_timeouts_are_bounded(self):
        self.assertIn("CLOSE_ORDER_REMAINS_PENDING_AFTER_10_SECONDS", SOURCE)
        self.assertIn("InpArmTimeoutSeconds>300", SOURCE)
        self.assertIn("InpMaxQuoteAgeSeconds>10", SOURCE)

    def test_management_timer_is_mandatory_before_arming(self):
        self.assertIn("if(!EventSetTimer(1))", SOURCE)
        self.assertIn("REQUIRED_ONE_SECOND_MANAGEMENT_TIMER_COULD_NOT_BE_STARTED", SOURCE)

    def test_arm_deadline_is_checked_on_tick_submission_path(self):
        self.assertIn("ARM_WINDOW_EXPIRED_BEFORE_ELIGIBLE_TICK", SOURCE)
        self.assertIn("GetMicrosecondCount()-g_arm_start_us>(ulong)InpArmTimeoutSeconds*1000000", SOURCE)

    def test_position_poll_timing_is_not_mislabelled_as_fill_latency(self):
        self.assertIn("position_poll_detect_us", SOURCE)
        self.assertIn("position_poll_caveat", SOURCE)
        self.assertNotIn('WriteField("position_confirm_us"', SOURCE)

    def test_close_retcode_is_checked_and_uncertain_close_is_not_retried(self):
        self.assertIn("g_trade.ResultRetcode()", SOURCE)
        self.assertIn("close_accepted", SOURCE)
        self.assertIn("g_close_outcome_uncertain", SOURCE)
        self.assertIn("CLOSE_OUTCOME_UNCERTAIN_POSITION_STILL_OPEN_RECONCILE_MANUALLY", SOURCE)

    def test_flat_state_requires_complete_position_history_reconciliation(self):
        self.assertIn("CompleteFlatPosition", SOURCE)
        self.assertIn("HistorySelectByPosition(g_position_identifier)", SOURCE)
        self.assertIn('g_result="REVIEW"', SOURCE)
        self.assertIn("POSITION_HISTORY_RECONCILED", SOURCE)

    def test_only_expected_exit_reasons_can_pass(self):
        self.assertIn("bool ReconcileClosedPositionHistory", SOURCE)
        self.assertIn("deal_reason==DEAL_REASON_SL", SOURCE)
        self.assertIn("deal_reason==DEAL_REASON_EXPERT && exit_magic==InpMagicNumber", SOURCE)
        self.assertIn("EXPERT_EXIT_MAGIC_MISMATCH", SOURCE)
        self.assertIn("UNEXPECTED_EXIT_"+'"+EnumToString(deal_reason)', SOURCE)

    def test_position_identifier_links_entry_and_exit_deals(self):
        self.assertIn("POSITION_IDENTIFIER", SOURCE)
        self.assertIn("DEAL_POSITION_ID", SOURCE)
        self.assertIn("ENTRY_DEAL_POSITION_ID_MISMATCH", SOURCE)
        self.assertIn("EXIT_DEAL_POSITION_ID_MISMATCH", SOURCE)

    def test_closed_position_is_reconciled_from_complete_history(self):
        self.assertIn("HistorySelectByPosition(g_position_identifier)", SOURCE)
        self.assertIn("HistoryDealsTotal()", SOURCE)
        self.assertIn("HistoryDealGetTicket(i)", SOURCE)
        self.assertIn("TOTAL_ENTRY_VOLUME_DOES_NOT_MATCH_REQUESTED_VOLUME", SOURCE)
        self.assertIn("TOTAL_EXIT_VOLUME_DOES_NOT_MATCH_TOTAL_ENTRY_VOLUME", SOURCE)
        self.assertIn("POSITION_HISTORY_RECONCILED", SOURCE)

    def test_fast_exit_before_position_poll_reconciles_by_position_id(self):
        reconcile=SOURCE.split("void ReconcilePosition()",1)[1].split("int OnInit()",1)[0]
        unknown=reconcile.split("if(g_state==ST_UNKNOWN)",1)[1].split("if(g_state==ST_PROTECTED)",1)[0]
        self.assertIn("else if(g_position_identifier>0)",unknown)
        self.assertIn('CompleteFlatPosition("ROUND_TRIP_HISTORY_RECONCILED")',unknown)
        self.assertIn("UNOWNED_POSITION_FOUND_WHILE_ENTRY_RECONCILIATION_EXPECTED",unknown)
        self.assertNotIn("g_exit_deal>0 && g_entry_deal>0",unknown)

    def test_any_symbol_pending_order_blocks_flat_pass(self):
        helper=SOURCE.split("bool HasPendingOrderOnSymbol()",1)[1].split("bool ReconcileClosedPositionHistory",1)[0]
        self.assertIn('OrderGetString(ORDER_SYMBOL)==_Symbol',helper)
        self.assertNotIn("ORDER_MAGIC",helper)
        complete=SOURCE.split("void CompleteFlatPosition",1)[1].split("void ReconcilePosition",1)[0]
        self.assertIn("HasPendingOrderOnSymbol()",complete)
        self.assertIn("PENDING_ORDER_REMAINS_AFTER_SYMBOL_POSITION_FLAT",complete)

    def test_history_pass_requires_expected_close_ownership_and_reason(self):
        self.assertIn("exit_magic==InpMagicNumber", SOURCE)
        self.assertIn("UNEXPECTED_CLOSE_BY", SOURCE)
        self.assertIn("EXPERT_EXIT_MAGIC_MISMATCH", SOURCE)
        self.assertIn("bool ReconcileClosedPositionHistory", SOURCE)

    def test_other_execution_fees_are_in_risk_budget_and_history(self):
        self.assertIn("InpOtherFeeReservePerLot", SOURCE)
        self.assertIn("DEAL_FEE", SOURCE)
        self.assertIn("WriteField(\"fee\"", SOURCE)

    def test_history_reconciliation_checks_entry_exit_direction_and_stop_attribution(self):
        self.assertIn("DEAL_TYPE_BUY", SOURCE)
        self.assertIn("DEAL_TYPE_SELL", SOURCE)
        self.assertIn("ENTRY_DEAL_OWNERSHIP_DIRECTION_MISMATCH_OR_REVERSAL", SOURCE)
        self.assertIn("EXIT_DEAL_DIRECTION_DOES_NOT_MATCH_POSITION_SIDE", SOURCE)
        self.assertIn("EXPERT_EXIT_MAGIC_MISMATCH", SOURCE)
        self.assertIn("UNEXPECTED_CLOSE_BY", SOURCE)

    def test_market_entries_require_fill_or_kill(self):
        self.assertIn("filling=ORDER_FILLING_FOK", SOURCE)
        self.assertIn("SYMBOL_FILLING_FOK", SOURCE)
        self.assertIn("SYMBOL_TRADE_EXECUTION_REQUEST", SOURCE)
        self.assertIn("SYMBOL_TRADE_EXECUTION_INSTANT", SOURCE)
        self.assertNotIn("filling=ORDER_FILLING_IOC", SOURCE)
        self.assertNotIn("filling=ORDER_FILLING_RETURN", SOURCE)

    def test_events_have_stable_tester_identity_and_monotonic_order(self):
        self.assertIn("InpTesterId", SOURCE)
        self.assertIn("event_id=InpTesterId", SOURCE)
        self.assertIn("g_event_sequence++", SOURCE)
        self.assertIn("GetMicrosecondCount()", SOURCE)
        self.assertIn('"local_monotonic_us"', SOURCE)
        self.assertIn('"position_identifier"', SOURCE)

    def test_symbol_contract_snapshot_is_recorded(self):
        for field in ("SYMBOL_POINT", "SYMBOL_DIGITS", "SYMBOL_TRADE_TICK_SIZE",
                      "SYMBOL_TRADE_TICK_VALUE_PROFIT", "SYMBOL_TRADE_TICK_VALUE_LOSS",
                      "SYMBOL_TRADE_CONTRACT_SIZE", "SYMBOL_VOLUME_MIN",
                      "SYMBOL_VOLUME_MAX", "SYMBOL_VOLUME_STEP",
                      "SYMBOL_CURRENCY_BASE", "SYMBOL_CURRENCY_PROFIT",
                      "SYMBOL_CURRENCY_MARGIN"):
            self.assertIn(field, SOURCE)

    def test_entry_summary_captures_configuration_and_cost_reserves(self):
        for field in ("commission_reserve_per_lot", "slippage_reserve_per_lot",
                      "other_fee_reserve_per_lot", "max_margin_use_percent",
                      "max_deviation_points", "max_quote_age_seconds",
                      "arm_timeout_seconds", "hold_seconds", "max_close_attempts"):
            self.assertIn(field, SOURCE)
        self.assertIn("cost_model_confirmed", SOURCE)

    def test_entry_precheck_captures_quote_and_account_context(self):
        self.assertIn("ENTRY_PRECHECK_SNAPSHOT", SOURCE)
        for field in ("entry_bid", "entry_ask", "entry_spread_points",
                      "entry_quote_time_msc", "entry_quote_age_seconds",
                      "free_margin_before_request", "equity_before_request",
                      "balance_before_request", "initial_free_margin",
                      "initial_equity", "initial_balance"):
            self.assertIn(field, SOURCE)

    def test_ordercheck_entry_and_close_retcode_are_separately_preserved(self):
        for field in ("ordercheck_retcode", "entry_retcode", "close_retcode",
                      "ordercheck_reported_margin", "ordercheck_reported_free_margin"):
            self.assertIn(field, SOURCE)
        self.assertIn("g_close_retcode=g_retcode", SOURCE)
        self.assertIn("g_entry_retcode=result.retcode", SOURCE)

    def test_partial_or_remainder_fills_escalate(self):
        self.assertIn("ENTRY_REMAINDER_ORDER_FOUND_AFTER_FILL_CANCEL_AND_RECONCILE_MANUALLY", SOURCE)
        self.assertIn("PARTIAL_OR_MISMATCHED_FILL_VOLUME_RECONCILE_MANUALLY", SOURCE)
        self.assertIn("g_retcode==TRADE_RETCODE_DONE_PARTIAL", SOURCE)

    def test_protected_flat_state_requires_complete_history_reconciliation(self):
        self.assertIn('CompleteFlatPosition("POSITION_FLAT_HISTORY_RECONCILED")', SOURCE)
        self.assertIn("EXIT_DEAL_DIRECTION_DOES_NOT_MATCH_POSITION_SIDE", SOURCE)
        self.assertIn("TOTAL_EXIT_VOLUME_DOES_NOT_MATCH_TOTAL_ENTRY_VOLUME", SOURCE)

    def test_unowned_position_is_not_mistaken_for_harness_flat_state(self):
        self.assertIn("POSITION_MAGIC_OWNERSHIP_MISMATCH_DURING_CLOSE", SOURCE)
        self.assertIn("UNOWNED_POSITION_FOUND_WHILE_HARNESS_POSITION_EXPECTED", SOURCE)
        self.assertIn("UNOWNED_POSITION_REMAINS_ON_SYMBOL_DURING_CLOSE", SOURCE)

    def test_uncertain_close_outcome_is_not_retried_and_flat_requires_history(self):
        self.assertIn("CLOSE_OUTCOME_UNCERTAIN_POSITION_STILL_OPEN_RECONCILE_MANUALLY", SOURCE)
        self.assertIn("g_close_outcome_uncertain", SOURCE)
        self.assertIn("Do not retry automatically", SOURCE)
        self.assertIn("CompleteFlatPosition(\"CLOSE_HISTORY_RECONCILED\")", SOURCE)
        self.assertIn("close_outcome_uncertain", SOURCE)

    def test_transaction_and_account_metrics_are_captured(self):
        self.assertIn("OnTradeTransaction", SOURCE)
        self.assertIn("ACCOUNT_LEVERAGE", SOURCE)
        self.assertIn("ACCOUNT_MARGIN_MODE", SOURCE)
        self.assertIn("TERMINAL_PING_LAST", SOURCE)
        self.assertIn("DEAL_COMMISSION", SOURCE)
        self.assertIn("DEAL_SWAP", SOURCE)
        self.assertIn("DEAL_PROFIT", SOURCE)

    def test_latency_components_are_separated_and_wait_logs_throttled(self):
        self.assertIn("ordercheck_call_us", SOURCE)
        self.assertIn("ordersend_call_us", SOURCE)
        self.assertIn("g_ordercheck_start_us=GetMicrosecondCount()", SOURCE)
        self.assertIn("g_send_start_us=GetMicrosecondCount()", SOURCE)
        self.assertIn("void LogWaitEvent", SOURCE)
        self.assertIn("now-g_last_wait_log_us>=1000000", SOURCE)

    def test_early_trade_callback_fields_are_not_overwritten_by_empty_result(self):
        self.assertIn("if(result.deal>0) g_entry_deal=result.deal;", SOURCE)
        self.assertIn("if(result.price>0.0) g_fill_price=result.price;", SOURCE)
        self.assertNotIn("\n   g_entry_deal=result.deal;", SOURCE)

    def test_arm_deadline_is_enforced_on_tick_not_only_timer(self):
        submit = SOURCE.split("void SubmitOneOrder()", 1)[1].split("bool HasOwnedPendingOrder()", 1)[0]
        self.assertIn("ARM_WINDOW_EXPIRED_BEFORE_ELIGIBLE_TICK", submit)
        self.assertIn("InpArmTimeoutSeconds*1000000", submit)

    def test_no_live_or_external_network_path(self):
        self.assertNotIn("OrderSendAsync", SOURCE)
        self.assertNotIn("WebRequest(", SOURCE)
        self.assertNotIn("SocketCreate(", SOURCE)

    def test_supports_parallel_eurusd_and_xauusd(self):
        self.assertIn('StringFind(symbol,"EURUSD")==0', SOURCE)
        self.assertIn('StringFind(symbol,"XAUUSD")==0', SOURCE)
        self.assertIn("ONLY_EURUSD_OR_XAUUSD_SUPPORTED", SOURCE)

    def test_per_instance_margin_cap_leaves_pair_headroom(self):
        self.assertIn("InpMaxMarginUsePercent=2.0", SOURCE)
        self.assertIn("InpMaxMarginUsePercent>2.0", SOURCE)


    def test_deinit_surfaces_every_symbol_position_and_unresolved_request(self):
        deinit = SOURCE.split("void OnDeinit", 1)[1].split("void OnTick", 1)[0]
        self.assertIn("for(int i=0;i<PositionsTotal();i++)", deinit)
        self.assertIn("PositionGetTicket(i)", deinit)
        self.assertIn("DEINIT_POSITION_ENUMERATION_FAILED_FAIL_CLOSED", deinit)
        self.assertIn("symbol_position_count++", deinit)
        self.assertIn("unowned_position_count++", deinit)
        self.assertIn("EA_REMOVED_WHILE_POSITION_OPEN_", deinit)
        self.assertIn("HasPendingOrderOnSymbol()", deinit)
        self.assertIn("g_state==ST_UNKNOWN || g_state==ST_CLOSING", deinit)
        self.assertIn("EA_REMOVED_WITH_UNRESOLVED_REQUEST_OR_CLOSE_STATE", deinit)


    def test_close_retries_are_limited_to_explicit_transient_rejections(self):
        helper = SOURCE.split("bool IsCloseRetryableRejectRetcode", 1)[1].split("void BeginClose", 1)[0]
        for retcode in ("TRADE_RETCODE_REQUOTE", "TRADE_RETCODE_PRICE_CHANGED",
                        "TRADE_RETCODE_PRICE_OFF"):
            self.assertIn(retcode, helper)
        for retcode in ("TRADE_RETCODE_DONE_PARTIAL", "TRADE_RETCODE_PLACED",
                        "TRADE_RETCODE_TIMEOUT", "TRADE_RETCODE_CONNECTION",
                        "TRADE_RETCODE_ERROR"):
            self.assertNotIn(retcode, helper)

        close = SOURCE.split("if(g_state==ST_CLOSING)", 1)[1].split("int OnInit()", 1)[0]
        self.assertIn("if(g_close_retcode==TRADE_RETCODE_DONE)", close)
        self.assertIn("CLOSE_REPORTED_DONE_BUT_POSITION_STILL_OPEN_AFTER_10_SECONDS", close)
        self.assertIn("CLOSE_REJECTION_NOT_ON_TRANSIENT_RETRY_WHITELIST", close)
        self.assertIn("IsCloseRetryableRejectRetcode(g_close_retcode)", close)

    def test_partial_placed_and_unknown_close_outcomes_are_never_auto_retried(self):
        begin = SOURCE.split("void BeginClose", 1)[1].split("void LogWaitEvent", 1)[0]
        self.assertIn("g_retcode==TRADE_RETCODE_DONE_PARTIAL", begin)
        self.assertIn("g_retcode==TRADE_RETCODE_PLACED", begin)
        self.assertIn("!close_complete && !retryable_rejection && !known_rejection", begin)
        reconcile = SOURCE.split("if(g_state==ST_CLOSING)", 1)[1].split("int OnInit()", 1)[0]
        self.assertLess(reconcile.index("if(g_close_outcome_uncertain)"),
                        reconcile.index("if(g_close_attempts>=InpMaxCloseAttempts)"))


if __name__ == "__main__":
    unittest.main()
