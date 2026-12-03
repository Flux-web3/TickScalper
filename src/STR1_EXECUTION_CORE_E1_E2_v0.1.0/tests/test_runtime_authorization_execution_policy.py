from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[3]
ADAPTER = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text(encoding="utf-8")
GOVERNOR = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")


class RuntimeAuthorizationExecutionPolicy(unittest.TestCase):
    def test_e2_checks_runtime_authority_before_reserving_risk(self):
        reserve = GOVERNOR.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertIn("STR1_RuntimeProductForStrategy(intent.strategy_id)", reserve)
        self.assertIn("STR1_RuntimeAuthorizeAccount(policy.expected_account_login,auth_product,auth_reason)", reserve)
        self.assertLess(reserve.index("STR1_RuntimeAuthorizeAccount"), reserve.index("BeginTransaction("))

    def test_e2_rechecks_authority_before_e1_submission(self):
        reserved = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        self.assertIn("STR1_RuntimeAuthorizeAccount(policy.expected_account_login,auth_product,auth_reason)", reserved)
        self.assertLess(reserved.index("STR1_RuntimeAuthorizeAccount"), reserved.index("BeginTransaction("))

    def test_e1_rechecks_authority_before_request_build(self):
        validator = ADAPTER.split("bool ValidateIntentDecision", 1)[1].split("bool BuildMarketRequest", 1)[0]
        self.assertIn("STR1_RuntimeAuthorizeAccount(policy.expected_account_login,auth_product,auth_reason)", validator)

    def test_close_path_does_not_depend_on_online_allowlist(self):
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        visible = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("bool ReleasePreSend", 1)[0]
        self.assertNotIn("STR1_RuntimeAuthorizeAccount", close)
        self.assertNotIn("STR1_RuntimeAuthorizeAccount", visible)


if __name__ == "__main__":
    unittest.main()
