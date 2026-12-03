from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[3]
ALLOWLIST = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_AccountAllowlist.mqh").read_text(encoding="utf-8")
HARNESS = (ROOT / "src/STR1_DEMO_EXEC_HARNESS_v0.1.0/MQL5/Experts/STR1_DemoExecutionHarness.mq5").read_text(encoding="utf-8")
ADAPTER = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text(encoding="utf-8")
GOVERNOR = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")


class AccountAllowlistPolicyTests(unittest.TestCase):
    def test_allowlist_contains_exactly_the_seven_owner_supplied_logins(self):
        actual = {int(x) for x in re.findall(r"login\s*==\s*(\d+)", ALLOWLIST)}
        expected = {25397846, 25397488, 25397487, 25397446, 25398651, 25399329, 25399270}
        self.assertEqual(actual, expected)
        self.assertEqual(len(actual), 7)

    def test_nonpositive_and_unlisted_logins_are_denied(self):
        body = ALLOWLIST.split("bool STR1_IsAccountLoginAllowlisted", 1)[1]
        self.assertIn("if(login<=0) return false;", body)
        self.assertIn("return false;", body)
        self.assertNotIn("default: return true", body)

    def test_e0_requires_live_login_to_be_allowlisted_and_user_confirmed(self):
        self.assertIn('#include <STR1/Execution/STR1_AccountAllowlist.mqh>', HARNESS)
        self.assertIn("input long InpAccountLoginConfirmation=0;", HARNESS)
        validator = HARNESS.split("bool ValidateInputs", 1)[1].split("bool ExistingExposure", 1)[0]
        self.assertIn("STR1_IsAccountLoginAllowlisted(actual_login)", validator)
        self.assertIn("InpAccountLoginConfirmation!=actual_login", validator)
        self.assertLess(validator.index("ACCOUNT_LOGIN_NOT_ALLOWLISTED"), validator.index("if(!InpArmExecution)"))
        submit = HARNESS.split("void SubmitOneOrder", 1)[1].split("bool HasOwnedPendingOrder", 1)[0]
        self.assertIn("current_login!=InpAccountLoginConfirmation", submit)
        self.assertIn("ACCOUNT_LOGIN_CHANGED_OR_NOT_ALLOWLISTED_BEFORE_ENTRY", submit)

    def test_e1_blocks_new_entries_for_unlisted_logins_but_keeps_exit_path_independent(self):
        self.assertIn('#include "STR1_AccountAllowlist.mqh"', ADAPTER)
        validator = ADAPTER.split("bool ValidateIntentDecision", 1)[1].split("bool BuildMarketRequest", 1)[0]
        self.assertIn("STR1_IsAccountLoginAllowlisted((long)AccountInfoInteger(ACCOUNT_LOGIN))", validator)
        permissions = ADAPTER.split("bool TradePermissions", 1)[1].split("bool ValidateIntentDecision", 1)[0]
        self.assertNotIn("STR1_IsAccountLoginAllowlisted", permissions)

    def test_e2_blocks_unlisted_account_before_reservation_and_before_submit(self):
        self.assertIn('#include "STR1_AccountAllowlist.mqh"', GOVERNOR)
        reserve = GOVERNOR.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertGreaterEqual(reserve.count("STR1_IsAccountLoginAllowlisted"), 2)
        self.assertIn("ACCOUNT_LOGIN_NOT_ALLOWLISTED", reserve)
        revalidate = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        self.assertIn("STR1_IsAccountLoginAllowlisted", revalidate)

    def test_risk_reduction_close_paths_are_not_blocked_by_allowlist(self):
        visible = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("bool ReleasePreSend", 1)[0]
        after_flat = GOVERNOR.split("bool ReleaseAfterFlatHistory", 1)[1]
        self.assertNotIn("STR1_IsAccountLoginAllowlisted", visible)
        self.assertNotIn("STR1_IsAccountLoginAllowlisted", after_flat)


if __name__ == "__main__":
    unittest.main()
