from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
INCLUDE = ROOT / "MQL5" / "Include" / "STR1" / "Execution"
CONTRACTS = (INCLUDE / "STR1_ExecutionContracts.mqh").read_text(encoding="utf-8")
GOVERNOR = (INCLUDE / "STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
ADAPTER = (INCLUDE / "STR1_ExecutionAdapter.mqh").read_text(encoding="utf-8")
PROBE = (ROOT / "MQL5" / "Scripts" / "STR1_ExecutionCore_CompileProbe.mq5").read_text(encoding="utf-8")


class ExecutionCoreSourcePolicyTests(unittest.TestCase):
    def test_native_compile_probe_is_metadata_only_and_never_submits_orders(self):
        self.assertIn('#property version "1.010"', PROBE)
        self.assertIn('#include <STR1/Execution/STR1_ExecutionContracts.mqh>', PROBE)
        self.assertIn('#include <STR1/Execution/STR1_AccountRiskGovernor.mqh>', PROBE)
        self.assertIn('#include <STR1/Execution/STR1_ExecutionAdapter.mqh>', PROBE)
        self.assertIn("CSTR1AccountRiskGovernor governor;", PROBE)
        self.assertIn("governor.Init(reason)", PROBE)
        self.assertIn('input string InpEURUSDSymbol="EURUSD";', PROBE)
        self.assertIn('input string InpXAUUSDSymbol="XAUUSD";', PROBE)
        self.assertIn("PrintSymbolProfile(InpEURUSDSymbol)", PROBE)
        self.assertIn("PrintSymbolProfile(InpXAUUSDSymbol)", PROBE)
        for broker_api in ("OrderCheck(", "OrderSend(", "PositionClose(", ".Buy(", ".Sell("):
            self.assertNotIn(broker_api, PROBE)
        self.assertIn("no OrderCheck, no OrderSend, no close call", PROBE)
    def test_complex_reservation_structs_are_copied_field_by_field(self):
        self.assertIn("void CopyReservation", GOVERNOR)
        self.assertIn("CopyReservation(rows[n],row)", GOVERNOR)
        self.assertNotRegex(GOVERNOR, r"STR1_Reservation\s+\w+\s*=\s*rows\[")
        self.assertNotIn("rows[n]=row", GOVERNOR)
        self.assertIn("STR1_ClearRiskDecision(decision)", GOVERNOR)
        self.assertIn("STR1_ClearExecutionReport(report)", ADAPTER)

    def test_ledger_schema_binds_policy_and_approved_volume(self):
        self.assertIn('#define STR1_RISK_LEDGER_SCHEMA "STR1RISK4"', GOVERNOR)
        self.assertIn("count!=14", GOVERNOR)
        self.assertIn("row.intent_fingerprint=fields[11]", GOVERNOR)
        self.assertIn("fields[11]!=rows[index].intent_fingerprint", GOVERNOR)
        self.assertIn('row.intent_fingerprint+"|"', GOVERNOR)
        self.assertIn("row.approved_volume=StringToDouble(fields[8])", GOVERNOR)
        self.assertIn("row.risk_policy_id=fields[9]", GOVERNOR)
        self.assertIn("row.risk_policy_fingerprint=fields[10]", GOVERNOR)
        self.assertIn("fields[10]!=rows[index].risk_policy_fingerprint", GOVERNOR)
        self.assertIn("DoubleToString(row.approved_volume,8)", GOVERNOR)
        self.assertIn("row.intent_fingerprint=IntentFingerprint(intent)", GOVERNOR)

    def test_ledger_timestamps_use_epoch_on_write_and_replay_legacy_display_rows(self):
        parser = GOVERNOR.split("bool ParseLedgerTimestamp", 1)[1].split("bool ApplyLedgerLine", 1)[0]
        writer = GOVERNOR.split("bool AppendEvent", 1)[1].split("bool AppendHaltEvent", 1)[0]
        self.assertIn("StringToInteger(encoded)", parser)
        self.assertIn("StringToTime(encoded)", parser)
        self.assertIn("TimeToString(legacy,TIME_DATE|TIME_SECONDS)", parser)
        self.assertIn("TimeToString(legacy,TIME_DATE|TIME_MINUTES)", parser)
        self.assertIn('StringFormat("%I64d",(long)event_time)', writer)
        self.assertIn('action=="RESERVE" ? row.created_at : TimeTradeServer()', writer)
        self.assertNotIn('(string)TimeTradeServer()', writer)
        self.assertIn("LEDGER_RESERVATION_TIMESTAMP_INVALID", GOVERNOR)
        self.assertIn("LEDGER_EVENT_TIMESTAMP_INVALID", GOVERNOR)

    def test_versioned_contracts_exist(self):
        self.assertIn('STR1_EXEC_CONTRACT_VERSION "1.0.0"', CONTRACTS)
        self.assertIn('STR1_EXEC_SCHEMA_VERSION   "STR1_EXEC_CORE_0.1"', CONTRACTS)
        for name in ("STR1_TradeIntent", "STR1_RiskPolicy", "STR1_RiskDecision",
                     "STR1_ExecutionReport", "STR1_Reservation"):
            self.assertIn("struct " + name, CONTRACTS)

    def test_strategies_emit_intents_not_broker_requests(self):
        self.assertIn("intent_id", CONTRACTS)
        self.assertIn("strategy_id", CONTRACTS)
        self.assertIn("source_quote_time_msc", CONTRACTS)
        self.assertNotIn("OrderSend(", CONTRACTS)
        self.assertNotIn("CTrade", CONTRACTS)

    def test_persistent_ledger_is_account_scoped(self):
        build = GOVERNOR.split("string BuildAccountKey()", 1)[1].split("bool BeginTransaction", 1)[0]
        for field in ("ACCOUNT_COMPANY", "ACCOUNT_SERVER", "ACCOUNT_LOGIN", "ACCOUNT_CURRENCY"):
            self.assertIn(field, build)
        self.assertIn("FILE_COMMON", GOVERNOR)
        self.assertIn(".events", GOVERNOR)
        self.assertIn(".lock", GOVERNOR)

    def test_common_file_lock_is_exclusive_and_shared_state_is_not_chart_local(self):
        lock_open = GOVERNOR.split("lock_handle=FileOpen", 1)[1].split(";", 1)[0]
        self.assertIn("FILE_READ|FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON", lock_open)
        self.assertNotIn("FILE_SHARE_READ", lock_open)
        self.assertNotIn("FILE_SHARE_WRITE", lock_open)

    def test_ledger_is_append_only_and_fail_closed_on_corruption(self):
        append = GOVERNOR.split("bool AppendEvent", 1)[1].split("bool KillSwitchExists", 1)[0]
        self.assertIn("FileSeek(ledger_handle,0,SEEK_END)", append)
        self.assertIn("FileWriteString", append)
        self.assertIn("FileFlush", append)
        self.assertIn("LEDGER_CORRUPT_LINE_", GOVERNOR)
        self.assertNotIn("FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON", append)

    def test_duplicate_intents_are_never_reused_and_magic_symbol_is_unique(self):
        self.assertIn("INTENT_ID_ALREADY_SEEN_NEVER_REUSE", GOVERNOR)
        self.assertIn("ACTIVE_MAGIC_SYMBOL_ALREADY_RESERVED", GOVERNOR)
        self.assertIn("ACTIVE_SYMBOL_ALREADY_RESERVED", GOVERNOR)
        self.assertIn("FindActiveStrategySymbolReservation", GOVERNOR)
        self.assertIn("rows[i].strategy_id==strategy", GOVERNOR)
        self.assertIn("FindActiveMagicSymbol", GOVERNOR)
        self.assertIn("ValidateReservedIntent", GOVERNOR)
        self.assertIn("row.approved_volume", GOVERNOR)
        self.assertIn("row.risk_policy_id", GOVERNOR)

    def test_reservation_state_transitions_are_explicit(self):
        for state in ("RESERVE", "SUBMITTED", "UNKNOWN", "VISIBLE", "CLOSING", "RELEASE"):
            self.assertIn('"' + state + '"', GOVERNOR)
        self.assertIn("INVALID_RESERVATION_TRANSITION_TO_SUBMITTED", GOVERNOR)
        self.assertIn("INVALID_RESERVATION_TRANSITION_TO_UNKNOWN", GOVERNOR)
        self.assertIn("INVALID_RESERVATION_TRANSITION_TO_VISIBLE", GOVERNOR)
        self.assertIn("CLOSE_ADMISSION_REQUIRES_RECONCILED_POSITION_AND_NO_CLOSE_IN_FLIGHT", GOVERNOR)
        self.assertIn("rows[index].state!=STR1_RESERVATION_UNKNOWN", GOVERNOR)
        self.assertIn("ACCOUNT_KILL_SWITCH_ACTIVE_BEFORE_SUBMISSION", GOVERNOR)

    def test_risk_policy_requires_explicit_positive_limits(self):
        validate = GOVERNOR.split("bool ValidatePolicy", 1)[1].split("bool AccountMatchesPolicy", 1)[0]
        for field in ("reference_equity", "max_trade_risk_currency", "max_order_volume_lots", "max_total_open_risk_currency",
                      "max_symbol_open_risk_currency", "max_strategy_open_risk_currency", "max_margin_use_percent_equity",
                      "max_daily_loss_currency", "max_open_positions", "swap_reserve_per_lot"):
            self.assertIn(field, validate)
        self.assertIn("MASTER_TRADING_DISABLED", GOVERNOR)
        self.assertIn("policy.max_margin_use_percent_equity<=0.0", validate)
        self.assertIn("policy.max_order_volume_lots<=0.0", validate)
        self.assertIn("policy.max_open_positions<1", validate)
        self.assertNotIn("max_margin_use_percent_equity>4.0", validate)
        self.assertNotIn("max_order_volume_lots>0.01", validate)
        self.assertNotIn("max_open_positions>4", validate)

    def test_account_identity_is_exact_and_includes_mode(self):
        match = GOVERNOR.split("bool AccountMatchesPolicy", 1)[1].split("bool IsValidIntent", 1)[0]
        for field in ("ACCOUNT_COMPANY", "ACCOUNT_SERVER", "ACCOUNT_CURRENCY",
                      "ACCOUNT_LOGIN", "ACCOUNT_TRADE_MODE"):
            self.assertIn(field, match)
        self.assertIn("expected_account_mode", match)
        self.assertIn("expected_account_mode!=ACCOUNT_TRADE_MODE_DEMO", GOVERNOR)
        self.assertIn("STRATEGY_TESTER_NOT_ALLOWED_FOR_E1_E2_DEMO_EXECUTION", GOVERNOR)

    def test_unprotected_existing_positions_fail_closed(self):
        self.assertIn("UNPROTECTED_EXISTING_POSITION_", GOVERNOR)
        self.assertIn("POSITION_SL", GOVERNOR)
        self.assertIn("OrderCalcProfit", GOVERNOR)

    def test_pending_orders_block_new_risk_until_reconciled(self):
        self.assertIn("OrdersTotal()>0", GOVERNOR)
        self.assertIn("PENDING_ORDER_PRESENT_REQUIRES_RECONCILIATION", GOVERNOR)
        self.assertIn("ACCOUNT_MARGIN_MODE_RETAIL_HEDGING", GOVERNOR)
        self.assertNotIn("SAME_SYMBOL_POSITION_ALREADY_OPEN_V0_1_SINGLE_POSITION_MODE", GOVERNOR)
        self.assertIn("HEDGING_ACCOUNT_REQUIRED_FOR_INDEPENDENT_SAME_SYMBOL_STRATEGIES", GOVERNOR)

    def test_reservations_are_included_in_account_and_symbol_risk(self):
        measure = GOVERNOR.split("bool MeasureAccountExposure", 1)[1].split("bool CalculateDailyNetPnl", 1)[0]
        self.assertIn("rows[r].risk_currency", measure)
        self.assertIn("rows[r].symbol==proposed_symbol", measure)
        self.assertIn("rows[r].strategy_id==proposed_strategy", measure)
        self.assertIn("strategy_risk", measure)
        self.assertIn("rows[r].margin_currency", measure)
        self.assertIn("ACCOUNT_MARGIN", measure)
        self.assertIn("MathMax(0.0,actual_risk-reserved)", measure)

    def test_positions_are_matched_by_symbol_magic_and_not_double_counted(self):
        self.assertIn("FindMatchingActive(rows,symbol,magic)", GOVERNOR)
        self.assertIn("matched[reservation_index]=true", GOVERNOR)
        self.assertIn("open_position_count++", GOVERNOR)

    def test_daily_loss_excludes_cashflows_and_never_nets_floating_gains(self):
        daily = GOVERNOR.split("bool CalculateDailyNetPnl", 1)[1].split("int FindRowsAndCheckDuplicate", 1)[0]
        for token in ("DEAL_TYPE_BUY", "DEAL_TYPE_SELL", "DEAL_COMMISSION",
                      "DEAL_SWAP", "DEAL_FEE", "DEAL_TAX", "DEAL_TYPE_BALANCE",
                      "DEAL_TYPE_CREDIT", "DEAL_TYPE_CORRECTION",
                      "POSITION_PROFIT", "POSITION_SWAP",
                      "MathMin(0.0,position_net)"):
            self.assertIn(token, daily)
        self.assertNotIn("ACCOUNT_PROFIT", daily)
        self.assertNotIn("DEAL_TYPE_TAX", daily)
        self.assertIn("DAILY_HISTORY_CORRECTION_OR_CANCELED_TRADE_REQUIRES_RECONCILIATION", daily)
        admission = GOVERNOR.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertIn("DAILY_NET_PNL_LIMIT_REACHED_FOR_BROKER_DAY", admission)
        self.assertNotIn("PersistAccountHalt", admission.split("DAILY_NET_PNL_LIMIT_REACHED_FOR_BROKER_DAY", 1)[0].split("double daily_net", 1)[-1])

    def test_kill_switch_is_persistent_and_clear_requires_operator_confirmation(self):
        self.assertIn(".kill", GOVERNOR)
        self.assertIn("EnableMasterKillSwitch", GOVERNOR)
        self.assertIn("CLEAR_STR1_ACCOUNT_KILL_SWITCH", GOVERNOR)
        self.assertIn("CANNOT_CLEAR_KILL_SWITCH_WITH_ACTIVE_RESERVATIONS", GOVERNOR)
        self.assertIn("PERSISTENT_ACCOUNT_KILL_SWITCH_ACTIVE", GOVERNOR)

    def test_kill_switch_is_rechecked_under_the_account_lock(self):
        block = GOVERNOR.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertGreaterEqual(block.count("KillSwitchExists()"), 2)
        self.assertIn("exclusive account lock", block)

    def test_volume_sizing_uses_exact_requested_lot_and_broker_relative_step(self):
        block = GOVERNOR.split("double volume_min=SymbolInfoDouble", 1)[1].split("STR1_Reservation row", 1)[0]
        self.assertIn("SYMBOL_VOLUME_MIN", block)
        self.assertIn("SYMBOL_VOLUME_MAX", block)
        self.assertIn("SYMBOL_VOLUME_STEP", block)
        self.assertIn("double volume_steps=(intent.requested_volume-volume_min)/volume_step", block)
        self.assertIn("MathRound(volume_steps)", block)
        self.assertIn("REQUESTED_VOLUME_NOT_ALIGNED_TO_BROKER_VOLUME_STEP", block)
        self.assertIn("double approved_volume=NormalizeDouble(intent.requested_volume,8)", block)
        self.assertIn("REQUESTED_LOT_SIZE_EXCEEDS_REMAINING_TRADE_OR_OPEN_RISK_BUDGET", block)
        self.assertIn("REQUESTED_LOT_SIZE_EXCEEDS_REMAINING_MARGIN_BUDGET", block)
        self.assertNotIn("MathMin(intent.requested_volume,policy.max_order_volume_lots)", block)
        self.assertNotIn("for(int step=steps;step>=0;step--)", block)
        stop_calc = GOVERNOR.split("bool CalculateStopRisk", 1)[1].split("bool CalculateExistingStopRisk", 1)[0]
        self.assertIn("OrderCalcProfit", stop_calc)
        self.assertIn("OrderCalcMargin", block)

    def test_risk_and_margin_are_both_constrained_before_reservation(self):
        block = GOVERNOR.split("double available_margin=", 1)[1].split("STR1_Reservation row", 1)[0]
        self.assertIn("available_risk", block)
        self.assertIn("available_margin", block)
        self.assertIn("policy.max_trade_risk_currency", block)
        self.assertIn("policy.max_total_open_risk_currency", block)
        self.assertIn("policy.max_symbol_open_risk_currency", block)
        self.assertIn("policy.max_strategy_open_risk_currency", block)
        self.assertIn("policy.max_order_volume_lots", block)

    def test_reservation_is_durable_before_execution(self):
        submit = ADAPTER.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0]
        self.assertLess(submit.index("governor.MarkSubmitted"), submit.index("OrderSend(request,result)"))
        self.assertIn("OrderCheck(request,check)", submit)
        self.assertIn("check.retcode!=0", submit)

    def test_ordercheck_and_ordersend_are_not_confused_with_fills(self):
        submit = ADAPTER.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0]
        self.assertIn("SERVER_REPORTED_DONE_AWAIT_POSITION_AND_HISTORY_RECONCILIATION", submit)
        self.assertIn("result.retcode==TRADE_RETCODE_PLACED", submit)
        self.assertIn("IsDefinitiveRejectionRetcode(result.retcode)", submit)
        self.assertIn("STR1_EXEC_UNKNOWN", submit)

    def test_order_send_is_one_shot_per_adapter_method(self):
        submit = ADAPTER.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0]
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertEqual(submit.count("OrderSend("), 1)
        self.assertEqual(close.count("OrderSend("), 1)
        self.assertNotIn("OrderSendAsync", ADAPTER)

    def test_entry_requires_initial_stop_and_broker_supported_fok_or_ioc(self):
        build = ADAPTER.split("bool BuildMarketRequest", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        selector = ADAPTER.split("bool SelectSupportedFillMode", 1)[1].split("bool TradePermissions", 1)[0]
        self.assertIn("request.sl=stop", build)
        self.assertIn("request.type_filling=selected_fill_mode", build)
        self.assertIn("ORDER_FILLING_FOK", selector)
        self.assertIn("ORDER_FILLING_IOC", selector)
        self.assertIn("MARKET_EXECUTION_HAS_NO_SUPPORTED_FOK_OR_IOC_FILL_MODE", selector)

    def test_uncertain_entry_and_close_never_auto_retry(self):
        self.assertIn("OUTCOME_UNKNOWN_RESERVATION_RETAINED_NO_AUTOMATIC_RETRY", ADAPTER)
        self.assertIn("CLOSE_OUTCOME_UNKNOWN_DO_NOT_RETRY_AUTOMATICALLY", ADAPTER)
        self.assertNotIn("for(", ADAPTER.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0])

    def test_filled_position_acceptance_requires_identity_stop_and_volume(self):
        block = ADAPTER.split("bool ConfirmPositionVisible", 1)[1].split("bool CloseOwnedPositionOnce", 1)[0]
        for token in ("POSITION_MAGIC", "POSITION_TYPE", "POSITION_IDENTIFIER",
                      "governor.ValidateSubmittedIntent", "governor.ValidateFilledPositionRisk",
                      "observed_position_id"):
            self.assertIn(token, block)
        filled = GOVERNOR.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        for token in ("POSITION_SL", "POSITION_TP", "POSITION_VOLUME", "POSITION_PRICE_OPEN",
                      "live_take_profit", "intent.take_profit_price",
                      "POST_FILL_VOLUME_OR_SERVER_SLTP_DOES_NOT_MATCH_APPROVED_INTENT",
                      "POST_FILL_SINGLE_TRADE_RISK_OVERRUN",
                      "POST_FILL_ACCOUNT_RISK_LIMIT_OVERRUN",
                      "POST_FILL_SYMBOL_RISK_LIMIT_OVERRUN",
                      "POST_FILL_STRATEGY_RISK_LIMIT_OVERRUN",
                      "POST_FILL_ACCOUNT_MARGIN_LIMIT_OVERRUN",
                      "POST_FILL_MAX_POSITION_COUNT_OVERRUN"):
            self.assertIn(token, filled)

    def test_close_requires_owned_position_and_broker_supported_fill_mode(self):
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        for token in ("POSITION_MAGIC", "governor.ValidateVisiblePosition",
                      "OrderCheck(request,check)", "OrderSend(request,result)",
                      "request.type_filling=close_fill_mode",
                      "IOC_PARTIAL_CLOSE_REQUIRES_OPERATOR_RECONCILIATION",
                      "governor.EnableMasterKillSwitch"):
            self.assertIn(token, close)
        self.assertNotIn("POSITION_SL", close)
        self.assertNotIn("POSITION_PROTECTION_MISSING_ESCALATE", close)
        self.assertIn("price_bounded_close", close)
        self.assertIn("(price_bounded_close ? deviation_points : 0)", close)
        self.assertIn("SelectSupportedFillMode(symbol,close_fill_mode", close)
        validate = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("bool ValidateSubmittedIntent", 1)[0]
        self.assertNotIn("POSITION_SL", validate)

    def test_reservation_release_requires_flat_history(self):
        verify = GOVERNOR.split("bool VerifyFlatHistory", 1)[1].split("public:", 1)[0]
        self.assertNotIn("PositionSelect(symbol)", verify)
        for token in ("HasMatchingPositionOrOrder", "HistorySelectByPosition",
                      "DEAL_POSITION_ID", "DEAL_ENTRY_INOUT", "DEAL_VOLUME",
                      "DEAL_REASON_SL", "DEAL_REASON_EXPERT"):
            self.assertIn(token, verify)
        self.assertIn("POSITION_HISTORY_ENTRY_EXIT_VOLUME_MISMATCH", verify)

    def test_broker_order_routing_is_not_inside_contract_or_governor(self):
        self.assertNotIn("OrderSend(", CONTRACTS)
        self.assertNotIn("OrderSend(", GOVERNOR)
        self.assertIn("OrderSend(request,result)", ADAPTER)
        self.assertIn("STRATEGY_TESTER_NOT_ALLOWED_FOR_DEMO_EXECUTION", ADAPTER)
        self.assertIn("DEMO_ACCOUNT_REQUIRED", ADAPTER)

    def test_durable_reservation_binds_intent_volume_and_policy(self):
        validate = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        for token in ("row.strategy_id==intent.strategy_id", "row.symbol==intent.symbol",
                      "row.magic_number==intent.magic_number", "row.risk_policy_id==decision.policy_id",
                      "row.approved_volume-decision.approved_volume",
                      "row.risk_currency-decision.reserved_risk"):
            self.assertIn(token, validate)

    def test_unknown_or_closing_reservations_cannot_be_released_as_definitive_rejection(self):
        release = GOVERNOR.split("bool ReleaseDefinitiveRejection", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertIn("IsDefinitiveRejectionRetcode(retcode)", release)
        self.assertIn("rows[index].state!=STR1_RESERVATION_SUBMITTED", release)
        presend = GOVERNOR.split("bool ReleasePreSend", 1)[1].split("bool ReleaseDefinitiveRejection", 1)[0]
        self.assertIn("rows[index].state!=STR1_RESERVATION_RESERVED", presend)

    def test_unknown_and_closing_events_preserve_position_identifier(self):
        append = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        self.assertIn("persisted_position_id=(position_id>0?position_id:row.position_identifier)", append)
        self.assertIn('action=="CLOSING"', append)

    def test_kill_switch_is_checked_at_submission_admission_point(self):
        append = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        self.assertIn('action=="SUBMITTED" && KillSwitchExists()', append)
        self.assertIn("ACCOUNT_KILL_SWITCH_ACTIVE_BEFORE_SUBMISSION", append)

    def test_flat_release_requires_visible_closing_or_unknown_and_matching_position_id(self):
        release = GOVERNOR.split("bool ReleaseAfterFlatHistory", 1)[1].split("public:", 1)[0]
        self.assertIn("STR1_RESERVATION_VISIBLE", release)
        self.assertIn("STR1_RESERVATION_CLOSING", release)
        self.assertIn("row.position_identifier!=position_id", release)

    def test_existing_position_risk_uses_worse_of_stop_risk_and_current_adverse_float(self):
        measure = GOVERNOR.split("bool MeasureAccountExposure", 1)[1].split("bool CalculateDailyNetPnl", 1)[0]
        self.assertIn("OrderCalcProfit(order_type,symbol,volume,entry,mark,floating_pnl)", measure)
        self.assertIn("MathMax(actual_risk,MathMax(0.0,-floating_pnl))", measure)
        self.assertIn("swap_reserve_per_lot", measure)
        self.assertIn("EXISTING_POSITION_QUOTE_STALE_", measure)

    def test_policy_fingerprint_covers_all_risk_critical_fields(self):
        fingerprint = GOVERNOR.split("string PolicyFingerprint", 1)[1].split("bool BeginTransaction", 1)[0]
        for field in ("expected_company", "expected_server", "expected_account_currency",
                      "expected_account_login", "expected_account_mode", "reference_equity",
                      "max_trade_risk_currency", "max_total_open_risk_currency",
                      "max_symbol_open_risk_currency", "max_strategy_open_risk_currency",
                      "max_margin_use_percent_equity", "max_daily_loss_currency",
                      "commission_reserve_per_lot", "swap_reserve_per_lot",
                      "slippage_reserve_per_lot", "other_fee_reserve_per_lot",
                      "max_entry_deviation_points"):
            self.assertIn(field, fingerprint)
        self.assertNotIn("master_enabled", fingerprint)

    def test_v01_symbol_scope_is_only_eurusd_and_xauusd(self):
        symbols = GOVERNOR.split("bool SupportedSymbol", 1)[1].split("string PolicyFingerprint", 1)[0]
        self.assertIn('StringFind(symbol,"EURUSD")==0', symbols)
        self.assertIn('StringFind(symbol,"XAUUSD")==0', symbols)
        self.assertIn("!SupportedSymbol(intent.symbol)", GOVERNOR)

    def test_account_partition_and_policy_fingerprint_use_64_bit_hashing(self):
        account_hash = GOVERNOR.split("ulong AccountHash", 1)[1].split("string BuildAccountKey", 1)[0]
        self.assertIn("1469598103934665603", account_hash)
        self.assertIn("1099511628211", account_hash)
        self.assertNotIn("0xFFFFFFFF", account_hash)
        fingerprint = GOVERNOR.split("string PolicyFingerprint", 1)[1].split("bool BeginTransaction", 1)[0]
        self.assertIn("max_order_volume_lots", fingerprint)

    def test_profit_locking_existing_stop_does_not_make_risk_calculation_fail(self):
        existing = GOVERNOR.split("bool CalculateExistingStopRisk", 1)[1].split("int FindMatchingActive", 1)[0]
        self.assertIn("risk=MathMax(0.0,-pnl)", existing)
        measure = GOVERNOR.split("bool MeasureAccountExposure", 1)[1].split("bool CalculateDailyNetPnl", 1)[0]
        self.assertIn("CalculateExistingStopRisk", measure)
        self.assertIn("EXISTING_POSITION_TICKET_READ_FAILED", measure)

    def test_close_is_exclusively_admitted_before_ordercheck_and_send(self):
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertLess(close.index("governor.MarkClosing"), close.index("OrderCheck(request,check)"))
        self.assertLess(close.index("governor.MarkClosing"), close.index("OrderSend(request,result)"))
        self.assertNotIn("governor.MarkClosing", close[close.index("if(sent && result.retcode==TRADE_RETCODE_DONE)"):])

    def test_close_unknown_keeps_closing_lock_and_never_retries(self):
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        unknown = close.split("if(!sent || result.retcode==TRADE_RETCODE_PLACED", 1)[1]
        self.assertIn("RESERVATION_REMAINS_CLOSING", unknown)
        self.assertNotIn("governor.MarkUnknown", unknown)
        self.assertIn("RestoreVisibleAfterCloseFailure", close)

    def test_close_state_transition_requires_owned_position_not_protective_sl(self):
        append = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        self.assertIn("CLOSE_ADMISSION_REQUIRES_RECONCILED_POSITION_AND_NO_CLOSE_IN_FLIGHT", append)
        self.assertIn("rows[index].state!=STR1_RESERVATION_UNKNOWN", append)
        self.assertIn("CLOSE_ADMISSION_POSITION_NOT_VISIBLE_OR_NOT_OWNED", append)
        self.assertIn("STR1_RESERVATION_VISIBLE", append)
        closing = append.split('if(action=="CLOSING")', 1)[1].split('if(action=="VISIBLE")', 1)[0]
        self.assertNotIn("POSITION_SL", closing)
        visible = append.split('if(action=="VISIBLE")', 1)[1].split("if(!AppendEvent", 1)[0]
        self.assertNotIn("POSITION_SL", visible)

    def test_market_order_mode_is_verified(self):
        build = ADAPTER.split("bool BuildMarketRequest", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        self.assertIn("SYMBOL_ORDER_MARKET", build)
        self.assertIn("SYMBOL_MARKET_ORDER_MODE_NOT_ALLOWED", build)

    def test_full_intent_fingerprint_covers_all_order_critical_fields(self):
        fingerprint = GOVERNOR.split("string IntentFingerprint", 1)[1].split("bool BeginTransaction", 1)[0]
        for field in ("intent.intent_id", "intent.strategy_id", "intent.strategy_version",
                      "intent.symbol", "intent.side", "intent.magic_number",
                      "intent.requested_volume", "intent.reference_bid", "intent.reference_ask",
                      "intent.source_quote_time_msc", "intent.stop_loss_price",
                      "intent.take_profit_price", "intent.max_risk_account_currency",
                      "intent.max_spread_points", "intent.max_quote_age_seconds",
                      "intent.created_at", "intent.expires_at"):
            self.assertIn(field, fingerprint)
        self.assertIn('value.intent_fingerprint=""', CONTRACTS)

    def test_reservation_is_bound_to_original_intent_before_send_and_fill_confirmation(self):
        reserved = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        for token in ("row.intent_fingerprint==decision.intent_fingerprint",
                      "decision.intent_fingerprint==IntentFingerprint(intent)"):
            self.assertIn(token, reserved)
        submitted = GOVERNOR.split("bool ValidateSubmittedIntent", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        self.assertIn("rows[index].state!=STR1_RESERVATION_SUBMITTED", submitted)
        self.assertIn("rows[index].state!=STR1_RESERVATION_UNKNOWN", submitted)
        self.assertIn("row.intent_fingerprint==decision.intent_fingerprint", submitted)
        self.assertIn("row.risk_policy_fingerprint==decision.policy_fingerprint", submitted)
        self.assertIn("AccountMatchesPolicy(policy)", submitted)
        self.assertNotIn("ValidateAccountPolicyBinding", submitted)
        self.assertNotIn("decision.policy_id!=policy.policy_id", submitted)
        confirm = ADAPTER.split("bool ConfirmPositionVisible", 1)[1].split("bool CloseOwnedPositionOnce", 1)[0]
        self.assertIn("governor.ValidateSubmittedIntent(intent,policy,decision,reason)", confirm)

    def test_account_wide_policy_binding_prevents_divergent_chart_policies(self):
        self.assertIn('m_policy_path=folder+"\\\\"+m_account_key+".policy"', GOVERNOR)
        binding = GOVERNOR.split("bool ValidateAccountPolicyBinding", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        self.assertIn("ACCOUNT_RISK_POLICY_BINDING_MISSING", GOVERNOR)
        self.assertIn("allow_first_bind", binding)
        self.assertIn("ACCOUNT_RISK_POLICY_MISMATCH_REQUIRES_EXPLICIT_REBIND", binding)
        self.assertIn("ArraySize(rows)>0 || PositionsTotal()>0 || OrdersTotal()>0", binding)
        self.assertIn("CANNOT_INITIAL_BIND_POLICY_WITH_LEDGER_HISTORY_POSITIONS_OR_ORDERS", binding)
        evaluate = GOVERNOR.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertIn("ValidateAccountPolicyBinding(policy,rows,true,reason)", evaluate)
        self.assertIn("RebindAccountRiskPolicy", GOVERNOR)
        self.assertIn("REBIND_STR1_ACCOUNT_RISK_POLICY", GOVERNOR)

    def test_policy_rebind_requires_explicit_confirmation_and_flat_account(self):
        rebind = GOVERNOR.split("bool RebindAccountRiskPolicy", 1)[1].split("bool EnableMasterKillSwitch", 1)[0]
        self.assertIn('operator_confirmation!="REBIND_STR1_ACCOUNT_RISK_POLICY"', rebind)
        self.assertIn("HasActiveReservations(rows)", rebind)
        self.assertIn("PositionsTotal()>0 || OrdersTotal()>0", rebind)
        self.assertIn("WriteAccountPolicyBinding(policy,reason)", rebind)

    def test_position_close_remains_available_without_new_entry_risk_policy_gate(self):
        visible = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("\n   bool ", 1)[0]
        self.assertIn("AccountMatchesPolicy(policy)", visible)
        self.assertNotIn("ValidatePolicy(policy", visible)
        self.assertNotIn("policy_fingerprint", visible)
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertNotIn("policy.master_enabled", close)

    def test_failed_position_or_order_enumeration_is_treated_as_exposure(self):
        helper = GOVERNOR.split("bool HasMatchingPositionOrOrder", 1)[1].split("bool VerifyFlatHistory", 1)[0]
        self.assertIn("if(ticket==0) return true", helper)
        self.assertGreaterEqual(helper.count("if(ticket==0) return true"), 2)

    def test_reserved_intent_rechecks_the_account_policy_file(self):
        validate = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool ValidateVisiblePosition", 1)[0]
        self.assertIn("ValidateAccountPolicyBinding(policy,rows,false,reason)", validate)
        self.assertIn("ACCOUNT_RISK_POLICY_MISMATCH_REQUIRES_EXPLICIT_REBIND", GOVERNOR)
        self.assertIn(".policy", GOVERNOR)

    def test_account_policy_binding_file_is_verified_on_write_and_read(self):
        reader = GOVERNOR.split("bool ReadAccountPolicyBinding", 1)[1].split("bool WriteAccountPolicyBinding", 1)[0]
        writer = GOVERNOR.split("bool WriteAccountPolicyBinding", 1)[1].split("bool ValidateAccountPolicyBinding", 1)[0]
        for token in ("STR1POLICY1", "STR1POLICY2", "legacy=true",
                      "ACCOUNT_POLICY_BINDING_SCHEMA_OR_CONTENT_INVALID"):
            self.assertIn(token, reader)
        self.assertIn("FILE_READ|FILE_TXT|FILE_ANSI|FILE_COMMON", reader)
        self.assertIn("FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON", writer)
        self.assertIn(r'FileWriteString(handle,line+"\r\n")', writer)
        self.assertIn("DoubleToString(policy.reference_equity,12)", writer)
        self.assertIn("ReadAccountPolicyBinding(saved_fingerprint,saved_policy_id,", writer)
        self.assertIn("saved_reference_equity-policy.reference_equity", writer)

    def test_saved_policy_reuses_reference_equity_after_restart(self):
        loader = GOVERNOR.split("bool LoadBoundPolicyReferenceEquity", 1)[1].split("bool GetLastStrategyIntentTime", 1)[0]
        validator = GOVERNOR.split("bool ValidateAccountPolicyBinding", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        self.assertIn("reference_equity=saved_equity", loader)
        self.assertIn("STR1POLICY2", GOVERNOR)
        self.assertIn("LEGACY_ACCOUNT_RISK_POLICY_REQUIRES_EXPLICIT_REBIND", validator)
        self.assertIn("MathAbs(saved_reference_equity-policy.reference_equity)", validator)

    def test_strategy_cooldown_is_recovered_from_durable_ledger(self):
        lookup = GOVERNOR.split("bool GetLastStrategyIntentTime", 1)[1].split("bool RebindAccountRiskPolicy", 1)[0]
        self.assertIn("rows[i].created_at>last_intent_time", lookup)
        self.assertIn("rows[i].strategy_id!=strategy_id", lookup)
        self.assertIn("rows[i].magic_number!=magic", lookup)

    def test_account_policy_binding_first_write_requires_clean_account(self):
        binding = GOVERNOR.split("bool ValidateAccountPolicyBinding", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        self.assertIn("allow_first_bind", binding)
        self.assertIn("ArraySize(rows)>0 || PositionsTotal()>0 || OrdersTotal()>0", binding)
        self.assertIn("CANNOT_INITIAL_BIND_POLICY_WITH_LEDGER_HISTORY_POSITIONS_OR_ORDERS", binding)
        self.assertIn("WriteAccountPolicyBinding(policy,reason)", binding)

    def test_policy_rebind_is_operator_confirmed_and_prohibits_live_exposure(self):
        rebind = GOVERNOR.split("bool RebindAccountRiskPolicy", 1)[1].split("bool EnableMasterKillSwitch", 1)[0]
        self.assertIn("REBIND_STR1_ACCOUNT_RISK_POLICY", rebind)
        self.assertIn("POLICY_REBIND_REQUIRES_NO_ACTIVE_RESERVATIONS_POSITIONS_OR_ORDERS", rebind)
        self.assertIn("POLICY_REBIND_REQUIRES_MASTER_TRADING_OFF", rebind)
        self.assertIn("HasActiveReservations(rows)", rebind)

    def test_owner_recovery_can_release_abandoned_pre_send_reserved_rows_only_without_broker_evidence(self):
        recovery = GOVERNOR.split("bool ReconcileUnconfirmedSubmission", 1)[1].split("bool LoadBoundPolicyReferenceEquity", 1)[0]
        self.assertIn("abandoned_pre_send=(row.state==STR1_RESERVATION_RESERVED)", recovery)
        self.assertIn("uncertain_submission", recovery)
        self.assertIn("PRE_SEND_RESERVED_HAS_LIVE_POSITION_EVIDENCE_MANUAL_REVIEW_REQUIRED", recovery)
        self.assertIn("PRE_SEND_RESERVED_HAS_BROKER_DEAL_EVIDENCE_MANUAL_REVIEW_REQUIRED", recovery)
        self.assertIn("PRE_SEND_RESERVED_HAS_HISTORICAL_ORDER_EVIDENCE_MANUAL_REVIEW_REQUIRED", recovery)
        self.assertIn('string release_action=(abandoned_pre_send ? "RELEASE" : "NO_FILL_RELEASE")', recovery)
        self.assertIn("ABANDONED_PRE_SEND_RESERVED_INTENT_RELEASED_NO_BROKER_POSITION_ORDER_OR_HISTORY_EVIDENCE", recovery)

    def test_unreadable_position_or_order_enumeration_never_looks_flat(self):
        helper = GOVERNOR.split("bool HasMatchingPositionOrOrder", 1)[1].split("bool VerifyFlatHistory", 1)[0]
        self.assertGreaterEqual(helper.count("if(ticket==0) return true"), 2)
        state = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        self.assertIn("CLOSE_ADMISSION_POSITION_ENUMERATION_FAILED", state)
        self.assertIn("VISIBLE_POSITION_ENUMERATION_FAILED", state)

    def test_account_policy_fingerprint_excludes_entry_master_toggle_but_covers_all_limits(self):
        fingerprint = GOVERNOR.split("string PolicyFingerprint", 1)[1].split("string IntentFingerprint", 1)[0]
        self.assertNotIn("master_enabled", fingerprint)
        for field in ("max_order_volume_lots", "max_trade_risk_currency",
                      "max_total_open_risk_currency", "max_symbol_open_risk_currency",
                      "max_strategy_open_risk_currency", "max_margin_use_percent_equity",
                      "max_daily_loss_currency", "commission_reserve_per_lot",
                      "swap_reserve_per_lot", "slippage_reserve_per_lot",
                      "other_fee_reserve_per_lot"):
            self.assertIn(field, fingerprint)

    def test_inflight_trade_reconciliation_uses_immutable_prior_policy_after_settings_change(self):
        submitted = GOVERNOR.split("bool ValidateSubmittedIntent", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        self.assertIn("row.risk_policy_fingerprint==decision.policy_fingerprint", submitted)
        self.assertIn("row.intent_fingerprint==decision.intent_fingerprint", submitted)
        self.assertIn("AccountMatchesPolicy(policy)", submitted)
        self.assertNotIn("policy.master_enabled", submitted)
        self.assertNotIn("ValidatePolicy(policy", submitted)
        self.assertNotIn("ValidateAccountPolicyBinding", submitted)

    def test_entries_support_request_instant_market_ioc_and_not_exchange_execution(self):
        supported = ADAPTER.split("bool SelectSupportedFillMode", 1)[1].split("bool TradePermissions", 1)[0]
        self.assertIn("SYMBOL_TRADE_EXECUTION_REQUEST", supported)
        self.assertIn("SYMBOL_TRADE_EXECUTION_INSTANT", supported)
        self.assertIn("SYMBOL_TRADE_EXECUTION_MARKET", supported)
        self.assertNotIn("SYMBOL_TRADE_EXECUTION_EXCHANGE", supported)
        build = ADAPTER.split("bool BuildMarketRequest", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        self.assertIn("SelectSupportedFillMode(intent.symbol,selected_fill_mode", build)
        self.assertIn("MARKET_EXECUTION_HAS_NO_SUPPORTED_FOK_OR_IOC_FILL_MODE", supported)

    def test_market_execution_prefers_fok_then_ioc_and_handles_partial_results_safely(self):
        supported = ADAPTER.split("bool SelectSupportedFillMode", 1)[1].split("bool TradePermissions", 1)[0]
        self.assertIn("(modes & SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK", supported)
        self.assertIn("(modes & SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC", supported)
        self.assertLess(supported.index("SYMBOL_FILLING_FOK"), supported.index("SYMBOL_FILLING_IOC"))
        request = ADAPTER.split("request.type=order_type", 1)[1].split("request.type_filling=selected_fill_mode", 1)[0]
        self.assertIn("request.price=(price_bounded_execution ? entry : 0.0)", request)
        self.assertIn("policy.max_entry_deviation_points : 0", request)
        submit = ADAPTER.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0]
        self.assertIn("TRADE_RETCODE_DONE_PARTIAL", submit)
        self.assertIn("IOC_PARTIAL_ENTRY_REQUIRES_OPERATOR_RECONCILIATION", submit)
        self.assertIn("governor.EnableMasterKillSwitch", submit)
        self.assertNotIn("for(", submit)
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertIn("IOC_PARTIAL_CLOSE_REQUIRES_OPERATOR_RECONCILIATION", close)
        self.assertIn("governor.EnableMasterKillSwitch", close)
        self.assertIn("POST_FILL_ACTUAL_ENTRY_PRICE_EXCEEDS_INTENT_DEVIATION", GOVERNOR)
        self.assertIn("POST_FILL_SINGLE_TRADE_RISK_OVERRUN", GOVERNOR)

    def test_price_bounded_execution_is_only_used_for_request_and_instant_modes(self):
        supported = ADAPTER.split("bool SelectSupportedFillMode", 1)[1].split("bool TradePermissions", 1)[0]
        self.assertIn("price_bounded=(execution==SYMBOL_TRADE_EXECUTION_REQUEST", supported)
        self.assertIn("SYMBOL_TRADE_EXECUTION_INSTANT", supported)
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertIn("SelectSupportedFillMode(symbol,close_fill_mode", close)

    def test_postfill_risk_validation_runs_before_position_becomes_visible(self):
        confirm = ADAPTER.split("bool ConfirmPositionVisible", 1)[1].split("bool CloseOwnedPositionOnce", 1)[0]
        self.assertLess(confirm.index("governor.ValidateFilledPositionRisk"),
                        confirm.index("governor.MarkBrokerVisible"))
        filled = GOVERNOR.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        for token in ("OrderCalcProfit", "MeasureAccountExposure",
                      "PersistAccountHalt", 'AppendEvent(ledger_handle,"UNKNOWN",row,position_id',
                      "POSITION_IDENTIFIER", "POSITION_SL", "POST_FILL_ACTUAL_ENTRY_PRICE_EXCEEDS_INTENT_DEVIATION"):
            self.assertIn(token, filled)
        self.assertNotIn("CalculateDailyNetPnl", filled)
        presend = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        self.assertIn("CalculateDailyNetPnl(daily_net,daily_reason)", presend)
        self.assertIn("DAILY_NET_PNL_LIMIT_REACHED_BEFORE_SUBMISSION", presend)

    def test_postfill_risk_breach_preserves_unknown_reservation_and_halts_account(self):
        filled = GOVERNOR.split("bool ValidateFilledPositionRisk", 1)[1].split("bool ValidateReservedIntent", 1)[0]
        for token in ("POST_FILL_SINGLE_TRADE_RISK_OVERRUN",
                      "POST_FILL_ACCOUNT_RISK_LIMIT_OVERRUN",
                      "POST_FILL_SYMBOL_RISK_LIMIT_OVERRUN",
                      "POST_FILL_STRATEGY_RISK_LIMIT_OVERRUN",
                      "POST_FILL_ACCOUNT_MARGIN_LIMIT_OVERRUN",
                      "POST_FILL_MAX_POSITION_COUNT_OVERRUN",
                      "PersistAccountHalt(ledger_handle,breach,halt_error)"):
            self.assertIn(token, filled)
        self.assertIn('AppendEvent(ledger_handle,"UNKNOWN",row,position_id', filled)

    def test_postfill_identity_failure_does_not_lose_the_observed_position_id(self):
        confirm = ADAPTER.split("bool ConfirmPositionVisible", 1)[1].split("bool CloseOwnedPositionOnce", 1)[0]
        self.assertIn("observed_position_id", confirm)
        self.assertIn("governor.MarkUnknown(intent.intent_id,state_reason,position_identifier)", confirm)
        self.assertIn("POST_FILL_POSITION_IDENTITY_MISMATCH", GOVERNOR)

    def test_account_halt_is_replayed_from_append_only_ledger(self):
        loader = GOVERNOR.split("bool LoadLedger", 1)[1].split("bool AppendEvent", 1)[0]
        self.assertIn("m_persistent_halt=false", loader)
        self.assertIn("STR1HALT1", loader)
        self.assertIn('halt_fields[1]!="HALT"', loader)
        self.assertIn('halt_fields[1]!="CLEAR"', loader)
        self.assertIn('m_persistent_halt=(halt_fields[1]=="HALT")', loader)
        self.assertIn("last_halt_event", loader)
        self.assertIn("LEDGER_CORRUPT_HALT_EVENT_LINE_", loader)

    def test_halt_persists_to_both_marker_files_and_ledger_event(self):
        persist = GOVERNOR.split("bool PersistAccountHalt", 1)[1].split("bool KillSwitchExists", 1)[0]
        self.assertIn("WriteKillSwitch(reason)", persist)
        self.assertIn('AppendHaltEvent(ledger_handle,"HALT",reason,ledger_error)', persist)
        self.assertIn("m_persistent_halt=true", persist)
        exists = GOVERNOR.split("bool KillSwitchExists", 1)[1].split("bool WriteKillSwitch", 1)[0]
        self.assertIn("m_persistent_halt", exists)
        self.assertIn("m_kill_path", exists)
        self.assertIn("m_halt_path", exists)
        writer = GOVERNOR.split("bool WriteKillSwitch", 1)[1].split("bool ValidatePolicy", 1)[0]
        self.assertIn("m_kill_path", writer)
        self.assertIn("m_halt_path", writer)

    def test_operator_clear_requires_flat_account_and_persistent_clear_event(self):
        clear = GOVERNOR.split("bool ClearMasterKillSwitch", 1)[1].split("bool EvaluateAndReserve", 1)[0]
        self.assertIn('operator_confirmation!="CLEAR_STR1_ACCOUNT_KILL_SWITCH"', clear)
        self.assertIn("PositionsTotal()>0 || OrdersTotal()>0", clear)
        self.assertIn("AppendHaltEvent(ledger_handle,\"CLEAR\",\"OPERATOR_CONFIRMED_CLEAR\",clear_reason)", clear)
        self.assertIn("m_persistent_halt=false", clear)

    def test_emergency_halt_attempts_marker_files_when_lock_or_ledger_unavailable(self):
        enable = GOVERNOR.split("bool EnableMasterKillSwitch", 1)[1].split("bool ClearMasterKillSwitch", 1)[0]
        self.assertIn("if(!BeginTransaction(lock_handle,ledger_handle,error))", enable)
        self.assertIn("bool marker_only=WriteKillSwitch(reason)", enable)
        self.assertIn("EMERGENCY_HALT_MARKER_WRITTEN_LOCK_UNAVAILABLE_LEDGER_EVENT_PENDING", enable)
        self.assertIn("EMERGENCY_HALT_MARKER_WRITTEN_LEDGER_CORRUPT_LEDGER_EVENT_UNAVAILABLE", enable)
        self.assertIn("m_persistent_halt=true", enable)

    def test_postfill_wrong_magic_or_side_preserves_observed_position_id(self):
        confirm = ADAPTER.split("bool ConfirmPositionVisible", 1)[1].split("bool CloseOwnedPositionOnce", 1)[0]
        self.assertLess(confirm.index("observed_position_id==0"),
                        confirm.index("observed_magic!=intent.magic_number"))
        self.assertLess(confirm.index("position_identifier=observed_position_id"),
                        confirm.index("observed_magic!=intent.magic_number"))
        self.assertIn("governor.MarkUnknown(intent.intent_id,state_reason,observed_position_id)", confirm)
        self.assertIn('governor.EnableMasterKillSwitch("POST_FILL_POSITION_OWNERSHIP_MISMATCH"', confirm)

    def test_emergency_close_of_unprotected_position_is_not_blocked_by_missing_sl(self):
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        self.assertIn("governor.ValidateVisiblePosition", close)
        self.assertIn("governor.MarkClosing", close)
        self.assertNotIn("POSITION_SL", close)
        visible = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("bool ValidateSubmittedIntent", 1)[0]
        self.assertNotIn("POSITION_SL", visible)
        append = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        closing = append.split('if(action=="CLOSING")', 1)[1].split('if(action=="VISIBLE")', 1)[0]
        self.assertNotIn("POSITION_SL", closing)

    def test_ambiguous_close_requires_explicit_manual_reconciliation_before_retry(self):
        manual = GOVERNOR.split("bool RestoreVisibleAfterManualCloseReconciliation", 1)[1].split("bool ValidateVisiblePosition", 1)[0]
        self.assertIn('operator_confirmation!="CONFIRM_CLOSE_REMAINS_OPEN"', manual)
        self.assertIn("MANUAL_CLOSE_RECONCILIATION_REQUIRES_DEMO_TERMINAL", manual)
        self.assertIn("MQLInfoInteger(MQL_TESTER)", manual)
        self.assertIn("STR1_RESERVATION_CLOSING", manual)
        self.assertIn("STR1_RESERVATION_UNKNOWN", manual)
        self.assertIn("row.position_identifier", manual)
        self.assertIn("MANUAL_CLOSE_RECONCILIATION_MATCHING_ORDER_STILL_EXISTS", manual)
        self.assertIn('AppendEvent(ledger_handle,"VISIBLE",row,row.position_identifier,reason)', manual)
        visible = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("bool ReleasePreSend", 1)[0]
        state_guard = visible.split("if(index<0 ||", 1)[1].split(")", 1)[0]
        self.assertIn("STR1_RESERVATION_VISIBLE", state_guard)
        self.assertIn("STR1_RESERVATION_UNKNOWN", state_guard)
        self.assertNotIn("STR1_RESERVATION_CLOSING", state_guard)

    def test_ledger_replay_rejects_duplicate_closing_and_duplicate_visible_events(self):
        ledger = GOVERNOR.split("bool ApplyLedgerLine", 1)[1].split("bool LoadLedger", 1)[0]
        closing = ledger.split('else if(action=="CLOSING")', 1)[1].split('else if(action=="RELEASE")', 1)[0]
        self.assertNotIn("prior_state!=STR1_RESERVATION_CLOSING", closing)
        visible = ledger.split('else if(action=="VISIBLE")', 1)[1].split('else if(action=="CLOSING")', 1)[0]
        self.assertNotIn("prior_state!=STR1_RESERVATION_VISIBLE", visible)
        self.assertIn("LEDGER_INVALID_CLOSING_TRANSITION", closing)
        self.assertIn("LEDGER_INVALID_VISIBLE_TRANSITION", visible)

    def test_ledger_release_requires_zero_id_before_position_or_exact_flat_position_id(self):
        ledger = GOVERNOR.split("bool ApplyLedgerLine", 1)[1].split("bool LoadLedger", 1)[0]
        release = ledger.split('else if(action=="RELEASE")', 1)[1].split("else", 1)[0]
        self.assertIn("pre_submission_release", release)
        self.assertIn("flat_position_release", release)
        self.assertIn("rows[index].position_identifier>0", release)
        self.assertIn("event_position_id==rows[index].position_identifier", release)
        self.assertIn("pre_submission_release && event_position_id!=0", release)
        self.assertIn("LEDGER_INVALID_RELEASE_TRANSITION_OR_POSITION_ID", release)

    def test_restore_after_definitive_close_failure_allows_missing_sl_but_requires_cancelling_order_absence(self):
        restore = GOVERNOR.split("bool RestoreVisibleAfterCloseFailure", 1)[1].split("bool RestoreVisibleAfterManualCloseReconciliation", 1)[0]
        self.assertIn('AppendStateEvent("VISIBLE",intent_id,0,reason,true)', restore)
        append = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        visible = append.split('if(action=="VISIBLE")', 1)[1].split("if(!AppendEvent", 1)[0]
        self.assertNotIn("POSITION_SL", visible)
        self.assertIn("VISIBLE_POSITION_MATCHING_ORDER_STILL_EXISTS", visible)
        self.assertIn("VISIBLE_POSITION_ORDER_ENUMERATION_FAILED", visible)

    def test_only_close_recovery_can_restore_closing_state_to_visible(self):
        append = GOVERNOR.split("bool AppendStateEvent", 1)[1].split("bool HasMatchingPositionOrOrder", 1)[0]
        visible_gate = append.split('if(action=="VISIBLE" &&', 1)[1].split(")", 1)[0]
        self.assertIn("allow_closing_restore", visible_gate)
        self.assertIn("rows[index].state==STR1_RESERVATION_CLOSING", visible_gate)
        broker_visible = GOVERNOR.split("bool MarkBrokerVisible", 1)[1].split("bool MarkUnknown", 1)[0]
        self.assertIn('AppendStateEvent("VISIBLE",intent_id,position_id,reason)', broker_visible)
        self.assertNotIn("allow_closing_restore", broker_visible)
        close_restore = GOVERNOR.split("bool RestoreVisibleAfterCloseFailure", 1)[1].split("bool RestoreVisibleAfterManualCloseReconciliation", 1)[0]
        self.assertIn('AppendStateEvent("VISIBLE",intent_id,0,reason,true)', close_restore)

    def test_kill_switch_clear_is_demo_terminal_only(self):
        clear = GOVERNOR.split("bool ClearMasterKillSwitch", 1)[1].split("bool EvaluateAndReserve", 1)[0]
        self.assertIn("MQLInfoInteger(MQL_TESTER)", clear)
        self.assertIn("ACCOUNT_TRADE_MODE_DEMO", clear)
        self.assertIn("KILL_SWITCH_CLEAR_REQUIRES_DEMO_TERMINAL", clear)
        self.assertIn('operator_confirmation!="CLEAR_STR1_ACCOUNT_KILL_SWITCH"', clear)


    def test_execution_report_uses_exact_request_quote_milliseconds(self):
        quote = ADAPTER.split("bool CurrentQuote", 1)[1].split("bool SelectSupportedFillMode", 1)[0]
        builder = ADAPTER.split("bool BuildMarketRequest", 1)[1].split("bool IsDefinitiveRejectionRetcode", 1)[0]
        submit = ADAPTER.split("bool SubmitMarketOnce", 1)[1].split("bool ConfirmPositionVisible", 1)[0]
        self.assertIn("tick.time_msc<=0", quote)
        self.assertIn("long &request_quote_time_msc", ADAPTER)
        self.assertIn("request_quote_time_msc=tick.time_msc", builder)
        self.assertIn("report.request_quote_time_msc=request_quote_time_msc", submit)
        self.assertNotIn("TimeTradeServer()*1000", submit)
        self.assertLess(submit.index("report.request_quote_time_msc=request_quote_time_msc"),
                        submit.index("OrderCheck(request,check)"))


    def test_ledger_has_no_fixed_intent_count_cap_and_fails_closed_on_memory_error(self):
        self.assertNotIn("STR1_RISK_MAX_LEDGER_ROWS", GOVERNOR)
        self.assertNotIn("ArraySize(rows)>=", GOVERNOR)
        parser = GOVERNOR.split("bool ApplyLedgerLine", 1)[1].split("bool ReadLedger", 1)[0]
        self.assertIn("ArrayResize(rows,n+1)", parser)
        self.assertIn("LEDGER_MEMORY_ALLOCATION_FAILED", parser)
        self.assertIn("LEDGER_DUPLICATE_INTENT", parser)

    def test_persistent_account_halt_activation_is_idempotent(self):
        activate = GOVERNOR.split("bool EnableMasterKillSwitch", 1)[1].split("bool ClearMasterKillSwitch", 1)[0]
        self.assertIn("if(KillSwitchExists())", activate)
        self.assertIn("PERSISTENT_ACCOUNT_KILL_SWITCH_ALREADY_ACTIVE", activate)


if __name__ == "__main__":
    unittest.main()
