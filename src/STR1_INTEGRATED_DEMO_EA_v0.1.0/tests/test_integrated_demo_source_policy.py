from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
BRIDGE = ROOT / "MQL5" / "Include" / "STR1" / "Integration" / "STR1_CandidateTradeIntentBridge.mqh"
PROBE = ROOT / "MQL5" / "Scripts" / "STR1_IntegratedDemo_CompileProbe.mq5"


class IntegratedDemoSourcePolicy(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.bridge = BRIDGE.read_text(encoding="utf-8")
        cls.probe = PROBE.read_text(encoding="utf-8")

    def test_bridge_contains_no_broker_execution_api(self):
        forbidden = (
            r"\bOrderSend\s*\(", r"\bOrderSendAsync\s*\(", r"\bOrderCheck\s*\("
            r"\bCTrade\b", r"\bPositionOpen\b", r"\bPositionClose\b",
            r"\bOrderModify\b", r"\bOrderDelete\b", r"\bMqlTradeRequest\b",
            r"\bMqlTradeResult\b", r"\bOrderCalcProfit\b",
        )
        for pattern in forbidden:
            with self.subTest(pattern=pattern):
                self.assertIsNone(re.search(pattern, self.bridge))

    def test_bridge_does_not_call_e1_or_e2(self):
        for token in ("EvaluateAndReserve(", "SubmitMarketOnce(",
                      "ConfirmPositionVisible(", "CloseOwnedPositionOnce(",
                      "MarkSubmitted(", "EnableMasterKillSwitch("):
            with self.subTest(token=token):
                self.assertNotIn(token, self.bridge)

    def test_submission_lock_is_explicitly_false(self):
        self.assertRegex(self.bridge, r"#define\s+STR1_E3_DEMO_SUBMISSION_ENABLED\s+false")
        self.assertRegex(self.bridge, r"bool\s+STR1_E3_DemoSubmissionEnabled\s*\(\s*void\s*\)\s*\{\s*return\s*\(\s*STR1_E3_DEMO_SUBMISSION_ENABLED\s*\)\s*;")

    def test_all_approvals_are_required(self):
        for token in ("candidate.risk_review_eligible", "parameter_set_approved",
                      "expected_net_edge_model_approved", "protective_exit_model_approved",
                      "cost_model_approved", "owner_risk_input_approved", "demo_profile_verified"):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_existing_e2_intent_fields_are_mapped(self):
        for token in ("intent.intent_id", "intent.strategy_id", "intent.strategy_version",
                      "intent.symbol", "intent.side", "intent.magic_number",
                      "intent.requested_volume", "intent.reference_bid",
                      "intent.reference_ask", "intent.source_quote_time_msc",
                      "intent.stop_loss_price", "intent.take_profit_price",
                      "intent.max_risk_account_currency", "intent.max_spread_points",
                      "intent.max_quote_age_seconds", "intent.created_at", "intent.expires_at"):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_intent_id_is_deterministic_and_checked_against_e2_token_rules(self):
        self.assertIn("STR1_IntentIdFromSignal(candidate.signal_id)", self.bridge)
        self.assertIn("STR1_IsSafeToken(intent_id,6,48)", self.bridge)
        self.assertIn("FNV-style digest", self.bridge)

    def test_stop_volume_quote_and_expiry_boundaries_are_enforced(self):
        for token in ("requested_volume_lots>0.01", "stop_loss_price>=features.bid",
                      "stop_loss_price<=features.ask", "STR1_IntentPriceAligned",
                      "context.quote_age_ms>config.max_quote_age_ms",
                      "envelope.max_quote_age_seconds>30", "envelope.expires_at<=now",
                      "envelope.max_risk_account_currency<=0.0"):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_probe_is_synthetic_and_has_no_execution_calls(self):
        self.assertIn("SYNTHETIC DATA ONLY", self.probe)
        self.assertIn("STR1_BuildTradeIntentFromCandidate", self.probe)
        for pattern in (r"\bOrderSend\s*\(", r"\bOrderCheck\s*\(", r"\bCTrade\b",
                        r"\bPositionClose\s*\(", r"\bEvaluateAndReserve\s*\(",
                        r"\bSubmitMarketOnce\s*\("):
            with self.subTest(pattern=pattern):
                self.assertIsNone(re.search(pattern, self.probe))

    def test_probe_contains_buy_sell_and_failure_coverage(self):
        for token in ("TestBuySellAndIdempotency", "TestApprovalAndContextBlocks",
                      "TestExecutionEnvelopeBlocks", "E3 submission switch remains hard-disabled"):
            with self.subTest(token=token):
                self.assertIn(token, self.probe)

    def test_demo_terminal_account_is_checked_independently(self):
        for token in ("TERMINAL_CONNECTED", "ACCOUNT_LOGIN",
                      "ACCOUNT_TRADE_MODE", "ACCOUNT_TRADE_MODE_DEMO"):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_audit_result_preserves_source_profile_and_model_approvals(self):
        for token in ("result.broker_profile_id", "result.instrument_profile_id",
                      "result.exact_symbol", "result.source_run_id",
                      "result.source_quote_sequence", "result.parameter_set_id",
                      "result.parameter_approval_reference",
                      "result.expected_net_edge_model_id",
                      "result.protective_exit_model_id"):
            with self.subTest(token=token):
                self.assertIn(token, self.bridge)

    def test_bridge_does_not_own_strategy_or_risk_policy(self):
        self.assertNotIn("SSTR1Config", self.bridge)
        self.assertNotIn("STR1_RiskPolicy", self.bridge)
        self.assertNotIn("STR1_RiskDecision", self.bridge)


if __name__ == "__main__":
    unittest.main()
