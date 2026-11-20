import pathlib
import re
import unittest


ROOT = pathlib.Path(__file__).resolve().parents[1]
MODULE = ROOT / "MQL5" / "Include" / "STR1" / "Strategy" / "STR1_TickMomentumCandidate.mqh"
PROBE = ROOT / "MQL5" / "Scripts" / "STR1_StrategyCandidate_CompileProbe.mq5"


class StrategyCandidateSourcePolicy(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.module = MODULE.read_text(encoding="utf-8")
        cls.probe = PROBE.read_text(encoding="utf-8")

    def test_candidate_module_has_no_broker_execution_apis(self):
        forbidden = (
            r"\bOrderSend\b", r"\bOrderSendAsync\b", r"\bOrderCheck\b",
            r"\bCTrade\b", r"\bPositionOpen\b", r"\bPositionClose\b",
            r"\bOrderModify\b", r"\bOrderDelete\b", r"\bMqlTradeRequest\b",
            r"\bMqlTradeResult\b",
        )
        for pattern in forbidden:
            with self.subTest(pattern=pattern):
                self.assertIsNone(re.search(pattern, self.module))

    def test_candidate_is_not_a_broker_or_risk_layer(self):
        self.assertNotIn("STR1_TradeIntent", self.module)
        self.assertNotIn("STR1_AccountRiskGovernor", self.module)
        self.assertNotIn("STR1_ExecutionAdapter", self.module)

    def test_config_requires_explicit_calibration_values(self):
        required = (
            "lookback_changes", "min_displacement_ticks",
            "min_directional_persistence", "max_spread_ticks",
            "max_intertick_gap_ms", "max_feature_horizon_ms",
            "max_quote_age_ms", "min_rms_mid_move_ticks",
            "max_rms_mid_move_ticks",
        )
        for field in required:
            with self.subTest(field=field):
                self.assertIn(field, self.module)
                self.assertRegex(
                    self.module,
                    rf"config\.{re.escape(field)}\s*(?:<=|<|>|>=)",
                )

    def test_live_quote_event_is_required_after_priming(self):
        self.assertIn("live_quote_seen", self.candidate)
        self.assertIn("WAITING_FOR_LIVE_QUOTE_EVENT", self.candidate)

    def test_unreviewed_tick_flags_fail_closed(self):
        self.assertIn("tick_flag_quality_reviewed", self.module)
        self.assertIn("TICK_FLAG_QUALITY_REVIEW_PENDING", self.module)

    def test_exact_symbol_and_profile_identity_are_required(self):
        for field in ("expected_broker_profile_id", "expected_instrument_profile_id",
                      "expected_symbol", "source_quote_sequence"):
            with self.subTest(field=field):
                self.assertIn(field, self.module)

    def test_research_candidate_cannot_bypass_model_approval(self):
        self.assertIn("parameter_set_approved", self.module)
        self.assertIn("expected_net_edge_model_approved", self.module)
        self.assertIn("protective_exit_model_approved", self.module)
        self.assertIn("RISK_REVIEW_READY_NOT_EXECUTION_APPROVAL", self.module)
        self.assertIn("RESEARCH_ONLY_MODEL_APPROVALS_PENDING", self.module)

    def test_signal_identity_uses_source_run_sequence_and_parameters(self):
        self.assertIn("source_run_id", self.module)
        self.assertIn("source_quote_sequence", self.module)
        self.assertIn("parameter_set_id", self.module)
        self.assertIn("STR1_CandidateSignalId", self.module)
        self.assertNotIn("STR1_CandidateHash", self.module)

    def test_candidate_reuses_existing_directional_strategy_engine(self):
        self.assertIn("CTickMomentumStrategy", self.module)
        self.assertIn("core_strategy.Evaluate", self.module)

    def test_probe_is_synthetic_and_does_not_trade(self):
        self.assertIn("SYNTHETIC DATA ONLY", self.probe)
        self.assertIn("STR1_EvaluateCandidate", self.probe)
        self.assertNotRegex(self.probe, r"\b(?:OrderSend|CTrade|PositionClose)\b")


if __name__ == "__main__":
    unittest.main()
