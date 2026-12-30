from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
HARNESS = (ROOT / "MQL5/Experts/TickScalper_E1_StopLimit_DemoHarness.mq5").read_text()
CONTRACTS = (ROOT / "MQL5/Include/STR1/Execution/STR1_ExecutionContracts.mqh").read_text()
GOVERNOR = (ROOT / "MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text()
PENDING_ADAPTER = (ROOT / "MQL5/Include/STR1/Execution/STR1_PendingStopLimitAdapter.mqh").read_text()


class StopLimitDemoHarnessSourcePolicyTests(unittest.TestCase):
    def test_demo_adapter_is_enabled_but_all_action_defaults_fail_closed(self):
        self.assertIn("#define STR1_E1_DEMO_BROKER_ACTIONS_ENABLED true", HARNESS)
        self.assertIn("STR1_DEMO_OBSERVE_ONLY=0", HARNESS)
        self.assertIn("InpAction=STR1_DEMO_OBSERVE_ONLY", HARNESS)
        self.assertIn("InpExpectedAccountLogin=0", HARNESS)
        self.assertIn('InpHarnessInstanceId=""', HARNESS)
        self.assertIn("InpArmManualAction=false", HARNESS)
        self.assertIn('InpOperatorConfirmation=""', HARNESS)
        self.assertIn("InpEnablePeriodicReconciliation=false", HARNESS)
        self.assertIn("InpRiskMasterEnabled=false", HARNESS)
        self.assertIn("InpPolicyMaxOrderVolumeLots=0.0", HARNESS)
        self.assertIn('#property version   "1.007"', HARNESS)

    def test_broker_send_cancel_and_reconcile_paths_are_behind_hard_source_gate(self):
        submit = HARNESS.split("void SubmitOnePendingOrder", 1)[1].split("void CancelOnePendingOrder", 1)[0]
        cancel = HARNESS.split("void CancelOnePendingOrder", 1)[1].split("void RunReconciliation", 1)[0]
        reconcile = HARNESS.split("void RunReconciliation", 1)[1].split("int OnInit", 1)[0]
        for block in (submit, cancel, reconcile):
            self.assertIn("STR1_E1_DEMO_BROKER_ACTIONS_ENABLED", block)
            self.assertIn("if(!STR1_E1_DEMO_BROKER_ACTIONS_ENABLED", block)
        self.assertEqual(submit.count("SubmitPendingStopLimitOnce("), 1)
        self.assertEqual(cancel.count("CancelPendingOrderOnce("), 1)
        self.assertEqual(reconcile.count("ReconcileAll("), 1)

    def test_exact_tickmill_demo_company_server_currency_and_login_pin(self):
        for token in (
            'ACCOUNT_TRADE_MODE_DEMO',
            'AccountInfoString(ACCOUNT_COMPANY)!="Tickmill Ltd"',
            'AccountInfoString(ACCOUNT_SERVER)!="Tickmill-Demo"',
            'AccountInfoString(ACCOUNT_CURRENCY)!="USD"',
            "ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING",
            "InpExpectedAccountLogin<=0",
            "ACCOUNT_LOGIN)!=InpExpectedAccountLogin",
            "TERMINAL_CONNECTED",
            "MQL_TESTER",
        ):
            self.assertIn(token, HARNESS)

    def test_exact_chart_symbol_and_supported_e1_instruments_are_required(self):
        self.assertIn("Symbol()!=InpSymbol", HARNESS)
        self.assertIn('StringFind(InpSymbol,"EURUSD")!=0', HARNESS)
        self.assertIn('StringFind(InpSymbol,"XAUUSD")!=0', HARNESS)

    def test_existing_account_policy_fingerprint_must_match_without_rebind(self):
        self.assertIn('TickScalper\\\\SharedRisk\\\\', HARNESS)
        self.assertIn('".policy"', HARNESS)
        # The schema check lives in the one strict reader the harness now calls.
        self.assertIn("STR1_ReadPolicyBindingFile(path,bound_fingerprint,bound_policy_id,reason)", HARNESS)
        audit = (ROOT / "MQL5/Include/STR1/Execution/STR1_SetupAudit.mqh").read_text(encoding="utf-8")
        reader = audit.split("bool STR1_ReadPolicyBindingFile", 1)[1].split("bool STR1_BrokerShows", 1)[0]
        self.assertIn('fields[0]!="STR1POLICY1"', reader)
        self.assertIn("bound_fingerprint!=(string)HarnessPolicyFingerprint(policy)", HARNESS)
        self.assertIn("ACCOUNT_POLICY_BINDING_FILE_MISSING_AUTOMATIC_FIRST_BIND_FORBIDDEN", HARNESS)
        self.assertIn("ACCOUNT_POLICY_BINDING_FINGERPRINT_MISMATCH_NO_AUTOMATIC_REBIND", HARNESS)
        self.assertNotIn("RebindAccountRiskPolicy(", HARNESS)
        self.assertNotIn("CLEAR_STR1_ACCOUNT_KILL_SWITCH", HARNESS)

    def test_harness_account_hash_and_policy_fingerprint_match_governor_contract(self):
        hash_body = HARNESS.split("ulong HarnessHash", 1)[1].split("string HarnessAccountKey", 1)[0]
        self.assertIn("1469598103934665603", hash_body)
        self.assertIn("hash^=(ulong)StringGetCharacter(value,i)", hash_body)
        self.assertIn("hash*=1099511628211", hash_body)
        fingerprint = HARNESS.split("ulong HarnessPolicyFingerprint", 1)[1].split("bool ExistingAccountPolicyBindingMatches", 1)[0]
        for field in (
            "policy.policy_id", "policy.expected_company", "policy.expected_server",
            "policy.expected_account_currency", "policy.expected_account_login",
            "policy.expected_account_mode", "policy.max_trade_risk_currency",
            "policy.max_order_volume_lots", "policy.max_total_open_risk_currency",
            "policy.max_symbol_open_risk_currency", "policy.max_strategy_open_risk_currency",
            "policy.max_margin_use_percent_equity", "policy.max_daily_loss_currency",
            "policy.max_open_positions", "policy.commission_reserve_per_lot",
            "policy.swap_reserve_per_lot", "policy.slippage_reserve_per_lot",
            "policy.other_fee_reserve_per_lot", "policy.max_entry_deviation_points",
        ):
            self.assertIn(field, fingerprint)
        self.assertIn("PolicyFingerprint", GOVERNOR)

    def test_account_login_is_not_written_to_experts_log(self):
        log_block = HARNESS.split("void PrintAccountFingerprint", 1)[1].split("void SubmitOnePendingOrder", 1)[0]
        self.assertIn("login_verified=true", log_block)
        self.assertNotIn("AccountInfoInteger(ACCOUNT_LOGIN)", log_block)

    def test_no_automatic_policy_rebind_or_halt_clear(self):
        self.assertNotIn("RebindAccountRiskPolicy(", HARNESS)
        self.assertNotIn("ClearMasterKillSwitch(", HARNESS)
        self.assertNotIn("FileDelete(", HARNESS)

    def test_submit_is_blocked_without_fast_periodic_reconciliation(self):
        submit = HARNESS.split("void SubmitOnePendingOrder", 1)[1].split("void CancelOnePendingOrder", 1)[0]
        guard = submit.index("SUBMIT requires periodic reconciliation enabled")
        reservation = submit.index("EvaluateAndReserve")
        broker_call = submit.index("SubmitPendingStopLimitOnce")
        self.assertLess(guard, reservation)
        self.assertLess(guard, broker_call)
        self.assertIn("!InpEnablePeriodicReconciliation", submit)
        self.assertIn("InpReconciliationIntervalSeconds>5", submit)

    def test_order_submission_requires_manual_arm_and_approval_phrase(self):
        self.assertIn("InpArmManualAction=false", HARNESS)
        self.assertIn("InpOperatorConfirmation", HARNESS)
        self.assertIn("STR1_DEMO_ARM_PHRASE", HARNESS)
        self.assertIn("InpOperatorConfirmation!=STR1_DEMO_ARM_PHRASE", HARNESS)
        self.assertIn("STR1_DEMO_CANCEL_PHRASE", HARNESS)
        submit = HARNESS.split("void SubmitOnePendingOrder", 1)[1].split("void CancelOnePendingOrder", 1)[0]
        cancel = HARNESS.split("void CancelOnePendingOrder", 1)[1].split("void RunReconciliation", 1)[0]
        self.assertIn("MessageBox(", submit)
        self.assertIn("submit_confirmation!=IDYES", submit)
        for shown in ("Max risk:", "Max spread:", "Risk policy:", "TP:"):
            self.assertIn(shown, submit)
        self.assertIn("MessageBox(", cancel)
        self.assertIn("cancel_confirmation!=IDYES", cancel)
        self.assertIn('target_record.strategy_id!="DEMO_HARNESS"', cancel)
        self.assertIn("target_record.symbol!=InpSymbol", cancel)
        self.assertIn("target_record.magic_number!=InpMagicNumber", cancel)

    def test_submitted_intent_is_one_shot_and_uses_existing_risk_governor(self):
        submit = HARNESS.split("void SubmitOnePendingOrder", 1)[1].split("void CancelOnePendingOrder", 1)[0]
        self.assertIn("g_action_dispatched", submit)
        self.assertIn("g_governor.EvaluateAndReserve", submit)
        self.assertIn("g_adapter.SubmitPendingStopLimitOnce", submit)
        self.assertNotIn("OrderSend(", submit)
        self.assertNotIn("OrderSendAsync(", submit)

    def test_cancel_reconciles_only_the_named_harness_owned_intent(self):
        cancel = HARNESS.split("void CancelOnePendingOrder", 1)[1].split("void RunReconciliation", 1)[0]
        self.assertIn("g_adapter.ReconcilePendingOrder(InpCancelIntentId", cancel)
        self.assertIn("reconciled_record.state==STR1_PENDING_WORKING", cancel)
        self.assertIn("reconciled_record.state==STR1_PENDING_ACTIVATED", cancel)
        self.assertIn("reconciled_record.state==STR1_PENDING_PARTIAL_FILL", cancel)
        self.assertIn("reconciled_record.state==STR1_PENDING_CANCEL_REQUESTED", cancel)
        self.assertIn("reconciled_record.state==STR1_PENDING_CANCEL_ACKNOWLEDGED", cancel)
        self.assertIn("No duplicate request will be sent", cancel)
        self.assertNotIn("g_adapter.ReconcileAll(", cancel)
        self.assertLess(cancel.index("ReconcilePendingOrder("), cancel.index("CancelPendingOrderOnce("))

    def test_submit_requires_empty_account_and_no_unresolved_pending_record(self):
        submit = HARNESS.split("void SubmitOnePendingOrder", 1)[1].split("void CancelOnePendingOrder", 1)[0]
        self.assertIn("AccountHasAnyExposure", submit)
        self.assertIn("g_journal.GetAll", submit)
        self.assertIn("if(unresolved)", submit)
        self.assertIn("STR1_DEMO_HARNESS_SUBMIT_REQUIRES_EMPTY_DEMO_ACCOUNT", HARNESS)

    def test_pending_intent_uses_five_minute_expiry_and_attaches_protection(self):
        builder = HARNESS.split("bool BuildPendingIntent", 1)[1].split("bool AccountHasAnyExposure", 1)[0]
        self.assertIn("STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS 300", HARNESS)
        self.assertIn("InpPendingLifetimeSeconds!=STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS", builder)
        self.assertIn("intent.pending_expiration=now+STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS", builder)
        self.assertIn("intent.pending_trigger_price=InpTriggerPrice", builder)
        self.assertIn("intent.pending_limit_price=InpProtectedLimitPrice", builder)
        self.assertIn("intent.stop_loss_price=InpStopLossPrice", builder)
        self.assertIn("intent.take_profit_price=InpTakeProfitPrice", builder)

    def test_risk_policy_defaults_fail_closed_and_respect_core_caps(self):
        self.assertIn("InpRiskMasterEnabled=false", HARNESS)
        self.assertIn("InpPolicyMaxOrderVolumeLots=0.0", HARNESS)
        self.assertIn("policy.max_order_volume_lots>0.01", HARNESS)
        self.assertIn("policy.max_margin_use_percent_equity>4.0", HARNESS)
        self.assertIn("policy.expected_account_mode=ACCOUNT_TRADE_MODE_DEMO", HARNESS)

    def test_periodic_timer_is_bounded_and_no_tick_strategy_logic_exists(self):
        self.assertIn("InpReconciliationIntervalSeconds<2", HARNESS)
        self.assertIn("InpReconciliationIntervalSeconds>5", HARNESS)
        self.assertIn("EventSetTimer(InpReconciliationIntervalSeconds)", HARNESS)
        self.assertIn("InpReconciliationIntervalSeconds>5", HARNESS)
        submit = HARNESS.split("void SubmitOnePendingOrder", 1)[1].split("void CancelOnePendingOrder", 1)[0]
        self.assertIn("InpEnablePeriodicReconciliation", submit)
        tick = HARNESS.split("void OnTick", 1)[1].split("void OnDeinit", 1)[0]
        self.assertIn("Intentionally empty", tick)
        self.assertNotIn("EvaluateAndReserve", tick)

    def test_harness_never_changes_positions_or_clears_safety_files(self):
        for forbidden in (
            "OrderSend(", "OrderSendAsync(", "PositionModify(",
            "PositionClose(", "PositionCloseBy(", "OrderDelete(",
            "ClearMasterKillSwitch(", "RebindAccountRiskPolicy(", "FileDelete(",
        ):
            self.assertNotIn(forbidden, HARNESS)

    def test_market_ioc_and_strategy_wiring_remain_disabled(self):
        self.assertIn("market_ioc_enabled=false", HARNESS)
        self.assertIn("strategies_connected=false", HARNESS)
        self.assertNotIn("STR1_ENTRY_MARKET", HARNESS)
        self.assertNotIn("STR-01", HARNESS)
        self.assertNotIn("STR-02", HARNESS)


if __name__ == "__main__":
    unittest.main()
