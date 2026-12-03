from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
BRIDGE = ROOT / "MQL5" / "Include" / "STR1" / "Integration" / "STR1_CandidateTradeIntentBridge.mqh"
PROBE = ROOT / "MQL5" / "Scripts" / "STR1_IntegratedDemo_CompileProbe.mq5"
EXPERT = ROOT / "MQL5" / "Experts" / "STR1_IntegratedDemoObserver.mq5"
PROFILES = ROOT / "MQL5" / "Include" / "TickScalper" / "Core" / "Profiles.mqh"
HEADERS = ROOT / "MQL5" / "Include" / "TickScalper" / "Telemetry" / "Headers.mqh"


class IntegratedDemoSourcePolicy(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bridge = BRIDGE.read_text(encoding="utf-8")
        cls.probe = PROBE.read_text(encoding="utf-8")
        cls.expert = EXPERT.read_text(encoding="utf-8")
        cls.profiles = PROFILES.read_text(encoding="utf-8")
        cls.headers = HEADERS.read_text(encoding="utf-8")

    def assert_no_execution_api(self, source, label):
        forbidden = (
            r"\bOrderSend\s*\(",
            r"\bOrderSendAsync\s*\(",
            r"\bOrderCheck\s*\(",
            r"\bCTrade\b",
            r"\bMqlTradeRequest\b",
            r"\bMqlTradeResult\b",
            r"\bPositionOpen\s*\(",
            r"\bPositionClose\s*\(",
            r"\bPositionModify\s*\(",
            r"\bOrderModify\s*\(",
            r"\bOrderDelete\s*\(",
            r"\bCloseOwnedPositionOnce\s*\(",
            r"\bSubmitMarketOnce\s*\(",
            r"\bEvaluateAndReserve\s*\(",
        )
        for pattern in forbidden:
            with self.subTest(source=label, pattern=pattern):
                self.assertIsNone(re.search(pattern, source))

    def test_bridge_contains_no_broker_execution_api(self):
        self.assert_no_execution_api(self.bridge, "bridge")

    def test_expert_is_read_only_and_has_no_execution_or_position_mutation_api(self):
        self.assert_no_execution_api(self.expert, "expert")
        self.assertNotIn("STR1_ExecutionAdapter.mqh", self.expert)
        self.assertNotIn("STR1_AccountRiskGovernor.mqh", self.expert)

    def test_intent_and_lock_hash_use_canonical_fnv1a64_offset(self):
        self.assertIn("token_bits=0xCBF29CE484222325", self.expert)
        self.assertIn("hash=0xCBF29CE484222325", self.bridge)
        self.assertIn("hash*=1099511628211", self.bridge)

    def test_vanished_instance_lease_fails_closed_without_reacquisition(self):
        acquire = self.expert.split("bool AcquireLock(void)", 1)[1].split("void ReleaseLock(void)", 1)[0]
        self.assertIn("GlobalVariableSetOnCondition(g_lock_name,g_lock_token,0.0)", acquire)
        self.assertIn("INSTANCE_LEASE_DISAPPEARED_DURING_ACQUIRE", acquire)
        self.assertNotIn("for(int attempt", acquire)
        self.assertNotIn("continue;", acquire)

    def test_same_symbol_instance_lock_uses_atomic_compare_and_set(self):
        self.assertIn("GlobalVariableTemp(g_lock_name)", self.expert)
        self.assertIn("GlobalVariableSetOnCondition(g_lock_name,g_lock_token,0.0)", self.expert)
        self.assertIn("GlobalVariableSetOnCondition(g_lock_name,0.0,g_lock_token)", self.expert)
        self.assertIn("g_lock_token=(double)token_bits", self.expert)
        self.assertIn("bool AcquireLock(void)", self.expert)
        self.assertNotIn("if(GlobalVariableCheck(g_lock_name))", self.expert)
        self.assertNotIn("GlobalVariableDel(g_lock_name)", self.expert)

    def test_account_access_uses_local_signed_license_and_contains_no_embedded_logins(self):
        self.assertIn('input long InpAuthorizedAccountNumber = 0;', self.expert)
        self.assertIn('long actual_login=AccountInfoInteger(ACCOUNT_LOGIN);', self.expert)
        self.assertIn('actual_login!=InpAuthorizedAccountNumber', self.expert)
        self.assertIn('STR1_LocalLicenseInitialize(InpAuthorizedAccountNumber,"E3_OBSERVER",authorization_reason)', self.expert)
        self.assertIn('#include <STR1/Access/STR1_LocalLicense.mqh>', self.expert)
        for login in ("25397846", "25397488", "25397487", "25397446", "25398651", "25399329", "25399270"):
            self.assertNotIn(login, self.expert)

    def test_local_license_fails_before_terminal_lease_or_output_creation(self):
        init = self.expert.split('int OnInit(void)', 1)[1].split('void OnDeinit', 1)[0]
        account_check = init.index('STR1_LocalLicenseInitialize(InpAuthorizedAccountNumber,"E3_OBSERVER",authorization_reason)')
        self.assertLess(account_check, init.index('AcquireLock()'))
        self.assertLess(account_check, init.index('FolderCreate("TickScalper")'))
        self.assertIn('return(INIT_PARAMETERS_INCORRECT);', init[:account_check])
        self.assertIn('return(INIT_FAILED);', init[account_check:])

    def test_expert_is_tickmill_demo_only_and_requires_exact_symbol(self):
        for token in (
            "STR1_PROFILE_TICKMILL_DEMO",
            "ACCOUNT_TRADE_MODE_DEMO",
            "INTEGRATED_DEMO_EA_REQUIRES_TICKMILL_DEMO_ACCOUNT",
            "InpExpectedSymbol!=_Symbol",
            "InpExpectedBrokerProfileId!=g_profile_name",
            "EXACT_EXPECTED_MARKET_WATCH_SYMBOL_REQUIRED_FOR_RESEARCH",
            "OWNER_ASSIGNED_INSTRUMENT_PROFILE_ID_REQUIRED_FOR_RESEARCH",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_observer_mode_can_capture_data_before_strategy_profile_is_assigned(self):
        self.assertIn("if(InpEvaluateResearchSignals)", self.expert)
        self.assertIn("DATA_ONLY_UNBOUND", self.expert)
        self.assertIn("Pure observer/data-capture mode may run before research profile IDs are assigned.", self.expert)

    def test_expert_reuses_loss_aware_existing_collector(self):
        for token in (
            "CollectAvailableTicks()",
            "CollectorAgeMs()",
            "g_last_collector_new_us",
            "CopyTicksRange",
            "CQuoteCursor",
            "g_cursor_prefix_incomplete",
            "g_recovery_required",
            "g_collector_integrity_fault",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_live_quote_must_be_observed_after_capture_is_armed(self):
        arm = self.expert.split("void TryArm(void)", 1)[1].split("// ---------------------------------------------------------------------------", 1)[0]
        self.assertRegex(arm, r"g_live_quote_seen\s*=\s*false;[\s\S]*?g_ontick_seen\s*=\s*false;[\s\S]*?g_last_live_callback_us\s*=\s*0;[\s\S]*?EvaluateLatestFeatures\(\);")
        self.assertIn("!context.live_quote_seen", self.bridge)

    def test_session_gate_requires_confirmed_os_time_sync(self):
        self.assertIn("InpOsTimeSync==STR1_TIMESYNC_CONFIRMED_ON && ApprovedSessionWindowIsCurrent()", self.expert)

    def test_feature_snapshot_and_candidate_keep_distinct_age_sources(self):
        self.assertIn("g_latest_features.quote_age_ms=GateAgeMs();", self.expert)
        self.assertIn("g_latest_features.quote_age_ms=callback_age_ms;", self.expert)
        self.assertIn("context.quote_age_ms=CollectorAgeMs();", self.expert)

    def test_held_intent_is_not_renewed_or_success_logged_without_both_rows(self):
        block = self.expert.split("if(STR1_BuildTradeIntentFromCandidate", 1)[1].split("else", 1)[0]
        self.assertLess(block.index("if(intent.intent_id!="), block.index("g_last_held_intent_expires_at=intent.expires_at;"))
        self.assertIn('bool event_logged=WriteRunEvent("E3_INTENT_PREPARED_HELD",detail);', block)
        self.assertIn('feature_logged=WriteFeatureRow("INTENT_PREPARED_HELD");', block)
        self.assertIn("if(!event_logged || !feature_logged)", block)
        self.assertIn('InvalidateRun("E3_INTENT_TELEMETRY_WRITE_FAILED");', block)
        self.assertLess(block.index("g_last_logged_intent_id=intent.intent_id;"), block.index("g_last_held_intent_expires_at=intent.expires_at;"))
        self.assertNotIn('WriteRunEvent("E3_INTENT_PREPARED_HELD",detail);\n               PrintFormat', block)

    def test_unexpired_local_held_intent_blocks_another_candidate(self):
        self.assertIn("bool HasActiveHeldIntent(void)", self.expert)
        self.assertIn("context.position_clear=(SymbolHasNoOpenExposure() && !HasActiveHeldIntent());", self.expert)
        self.assertIn("g_last_held_intent_expires_at=intent.expires_at;", self.expert)
        self.assertIn("g_last_held_intent_expires_at=0; // A stale quote invalidates", self.expert)
        self.assertIn("if(now<=0 || now<g_last_held_intent_expires_at)", self.expert)

    def test_profile_family_uses_case_insensitive_symbol_prefix(self):
        self.assertIn("Str1StartsWithIgnoreCase(_Symbol,STR1_SUPPORTED_SYMBOL_PREFIX_EURUSD)", self.expert)
        self.assertIn("STR1_SUPPORTED_SYMBOL_PREFIX_XAUUSD", self.expert)

    def test_expert_evaluates_candidate_and_only_logs_held_intent(self):
        for token in (
            "STR1_EvaluateCandidate",
            "context.live_quote_seen=g_live_quote_seen",
            "context.quote_age_ms=CollectorAgeMs()",
            "STR1_BuildTradeIntentFromCandidate",
            "E3_INTENT_PREPARED_HELD",
            "submit=false",
            "NO ORDER SUBMITTED",
            "STR1/Integration/STR1_CandidateTradeIntentBridge.mqh",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_all_candidate_and_approval_inputs_default_fail_closed(self):
        for token in (
            "InpEvaluateResearchSignals    = false",
            "InpParameterSetApproved         = false",
            "InpExpectedNetEdgeModelApproved = false",
            "InpProtectiveExitModelApproved  = false",
            "InpTickFlagProfileReviewed      = false",
            "InpApprovedSessionWindowConfirmed = false",
            "InpVolatilityRegimeApproved     = false",
            "InpOwnerRiskInputsApproved      = false",
            "InpCostModelApproved            = false",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_session_gate_uses_owner_window_and_current_broker_server_time(self):
        for token in (
            "ApprovedSessionWindowIsCurrent",
            "InpApprovedSessionWindowConfirmed",
            "InpApprovedSessionStartHour",
            "InpApprovedSessionStartMinute",
            "InpApprovedSessionEndHour",
            "InpApprovedSessionEndMinute",
            "TimeTradeServer()",
            "TimeToStruct(server_now,server_parts)",
            "start_minute<end_minute",
            "current_minute>=start_minute && current_minute<end_minute",
            "current_minute>=start_minute || current_minute<end_minute",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)
        self.assertIn("context.session_allowed=(InpOsTimeSync==STR1_TIMESYNC_CONFIRMED_ON && ApprovedSessionWindowIsCurrent())", self.expert)

    def test_profile_helper_explicitly_allows_only_eurusd_or_xauusd(self):
        self.assertIn('Str1StartsWithIgnoreCase(symbol,STR1_SUPPORTED_SYMBOL_PREFIX_EURUSD)', self.profiles)
        self.assertIn('Str1StartsWithIgnoreCase(symbol,STR1_SUPPORTED_SYMBOL_PREFIX_XAUUSD)', self.profiles)
        self.assertIn('#define STR1_SUPPORTED_SYMBOL_PREFIX_EURUSD "EURUSD"', self.expert + (ROOT / "MQL5" / "Include" / "TickScalper" / "Core" / "BuildInfo.mqh").read_text(encoding="utf-8"))
        self.assertIn("SYMBOL_NOT_EURUSD_OR_XAUUSD", self.profiles)

    def test_feature_schema_and_row_write_include_e3_columns(self):
        for token in (
            "candidate_status,candidate_direction,candidate_signal_id",
            "candidate_reason_code,candidate_reason,risk_review_eligible",
            "intent_bridge_status,intent_id,intent_bridge_reason_code",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.headers)
        for token in (
            "CandidateStatusName(g_candidate_decision.status)",
            "CandidateDirectionName(g_candidate_decision.direction)",
            "g_candidate_decision.signal_id",
            "g_candidate_decision.reason_code",
            "g_candidate_decision.risk_review_eligible",
            "IntentBridgeStatusName(g_intent_bridge_result.status)",
            "g_intent_bridge_result.intent_id",
            "g_intent_bridge_result.reason_code",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_ea_market_version_uses_required_three_by_three_format(self):
        self.assertRegex(self.expert, r'#property version "1\.\d{3}"')

    def test_e3_configuration_is_captured_in_owner_terminal_snapshot(self):
        for token in (
            'SnapReq("EA_INPUT","InpExpectedBrokerProfileId"',
            'SnapReq("EA_INPUT","InpExpectedInstrumentProfileId"',
            'SnapReq("EA_INPUT","InpExpectedSymbol"',
            'SnapReq("EA_INPUT","InpParameterSetId"',
            'SnapReq("EA_INPUT","InpParameterSetApproved"',
            'SnapReq("EA_INPUT","InpExpectedNetEdgeModelApproved"',
            'SnapReq("EA_INPUT","InpProtectiveExitModelApproved"',
            'SnapReq("EA_INPUT","InpTickFlagProfileReviewed"',
            'SnapReq("EA_INPUT","InpApprovedSessionWindowConfirmed"',
            'SnapReq("EA_INPUT","InpVolatilityRegimeApproved"',
            'SnapReq("EA_INPUT","InpOwnerRiskInputsApproved"',
            'SnapReq("EA_INPUT","InpCostModelApproved"',
            'SnapReq("EA_INPUT","InpIntentRequestedVolumeLots"',
            'SnapReq("EA_INPUT","InpIntentMaxRiskAccountCurrency"',
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_e3_numeric_inputs_fail_closed_on_invalid_values(self):
        for token in (
            "InpCandidateCooldownSeconds<1",
            "InpCandidateCooldownSeconds>3600",
            "InpMaxQuoteAgeMs<0",
            "InpIntentRequestedVolumeLots<0.0",
            "InpIntentStopLossPrice<0.0",
            "InpIntentTakeProfitPrice<0.0",
            "InpIntentMaxRiskAccountCurrency<0.0",
            "InpIntentMaxSpreadPoints<0",
            "InpIntentMaxQuoteAgeSeconds<0",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.expert)

    def test_bridge_does_not_call_e1_or_e2(self):
        for token in (
            "EvaluateAndReserve(",
            "SubmitMarketOnce(",
            "ConfirmPositionVisible(",
            "CloseOwnedPositionOnce(",
            "MarkSubmitted(",
            "EnableMasterKillSwitch(",
        ):
            with self.subTest(token=token):
                self.assertNotIn(token, self.bridge)

    def test_submission_lock_is_explicitly_false(self):
        self.assertRegex(self.bridge, r"#define\s+STR1_E3_DEMO_SUBMISSION_ENABLED\s+false")
        self.assertRegex(
            self.bridge,
            r"bool\s+STR1_E3_DemoSubmissionEnabled\s*\(\s*void\s*\)\s*\{\s*return\s*\(\s*STR1_E3_DEMO_SUBMISSION_ENABLED\s*\)\s*;",
        )

    def test_all_approvals_are_required(self):
        for token in (
            "candidate.risk_review_eligible",
            "parameter_set_approved",
            "expected_net_edge_model_approved",
            "protective_exit_model_approved",
            "cost_model_approved",
            "owner_risk_input_approved",
            "demo_profile_verified",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_existing_e2_intent_fields_are_mapped(self):
        for token in (
            "intent.intent_id",
            "intent.strategy_id",
            "intent.strategy_version",
            "intent.symbol",
            "intent.side",
            "intent.magic_number",
            "intent.requested_volume",
            "intent.reference_bid",
            "intent.reference_ask",
            "intent.source_quote_time_msc",
            "intent.stop_loss_price",
            "intent.take_profit_price",
            "intent.max_risk_account_currency",
            "intent.max_spread_points",
            "intent.max_quote_age_seconds",
            "intent.created_at",
            "intent.expires_at",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_intent_id_is_deterministic_and_checked_against_e2_token_rules(self):
        self.assertIn("STR1_IntentIdFromSignal(candidate.signal_id)", self.bridge)
        self.assertIn("STR1_IsSafeToken(intent_id,6,48)", self.bridge)
        self.assertIn("FNV-style digest", self.bridge)

    def test_stop_volume_quote_and_expiry_boundaries_are_enforced(self):
        for token in (
            "requested_volume_lots>0.01",
            "stop_loss_price>=features.bid",
            "stop_loss_price<=features.ask",
            "STR1_IntentPriceAligned",
            "context.quote_age_ms>config.max_quote_age_ms",
            "envelope.max_quote_age_seconds>30",
            "envelope.expires_at<=now",
            "envelope.max_risk_account_currency<=0.0",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_probe_is_synthetic_and_has_no_execution_calls(self):
        self.assertIn("SYNTHETIC DATA ONLY", self.probe)
        self.assertIn("STR1_BuildTradeIntentFromCandidate", self.probe)
        self.assert_no_execution_api(self.probe, "probe")

    def test_probe_contains_buy_sell_and_failure_coverage(self):
        for token in (
            "TestBuySellAndIdempotency",
            "TestApprovalAndContextBlocks",
            "TestExecutionEnvelopeBlocks",
            "E3 submission switch remains hard-disabled",
            "context.live_quote_seen=true;",
            "TestLiveQuoteRequiredAtBridge",
            "Bridge rejects pre-arm or missing live quote",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.probe)

    def test_demo_terminal_account_is_checked_independently(self):
        for token in (
            "TERMINAL_CONNECTED",
            "ACCOUNT_LOGIN",
            "ACCOUNT_TRADE_MODE",
            "ACCOUNT_TRADE_MODE_DEMO",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_audit_result_preserves_source_profile_and_model_approvals(self):
        for token in (
            "result.broker_profile_id",
            "result.instrument_profile_id",
            "result.exact_symbol",
            "result.source_run_id",
            "result.source_quote_sequence",
            "result.parameter_set_id",
            "result.parameter_approval_reference",
            "result.expected_net_edge_model_id",
            "result.protective_exit_model_id",
        ):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_bridge_does_not_own_strategy_or_risk_policy(self):
        self.assertNotIn("SSTR1Config", self.bridge)
        self.assertNotIn("STR1_RiskPolicy", self.bridge)
        self.assertNotIn("STR1_RiskDecision", self.bridge)


if __name__ == "__main__":
    unittest.main()
