from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[3]
ADAPTER = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text(encoding="utf-8")
GOVERNOR = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
LICENSE = (ROOT / "src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Include/STR1/Access/STR1_LocalLicense.mqh").read_text(encoding="utf-8")


class OfflineLicenseExecutionPolicy(unittest.TestCase):
    def test_e2_uses_cached_local_license_before_reserving_risk(self):
        reserve = GOVERNOR.split("bool EvaluateAndReserve", 1)[1].split("bool MarkSubmitted", 1)[0]
        self.assertIn("STR1_LocalProductForStrategy(intent.strategy_id)", reserve)
        self.assertIn("STR1_LocalLicenseIsActiveFor(auth_product)", reserve)
        self.assertNotIn("WebRequest", reserve)
        self.assertNotIn("CryptVerifySignature", reserve)

    def test_e2_rechecks_only_cached_license_flag_before_e1_submission(self):
        reserved = GOVERNOR.split("bool ValidateReservedIntent", 1)[1].split("bool MarkBrokerVisible", 1)[0]
        self.assertIn("STR1_LocalLicenseIsActiveFor(auth_product)", reserved)
        self.assertNotIn("WebRequest", reserved)
        self.assertNotIn("CryptVerifySignature", reserved)

    def test_e1_uses_cached_license_flag_and_no_network_or_file_io(self):
        validator = ADAPTER.split("bool ValidateIntentDecision", 1)[1].split("bool BuildMarketRequest", 1)[0]
        self.assertIn("STR1_LocalLicenseIsActiveFor(auth_product)", validator)
        self.assertNotIn("WebRequest", validator)
        self.assertNotIn("FileOpen", validator)
        self.assertNotIn("CryptVerifySignature", validator)

    def test_risk_reducing_close_and_reconciliation_do_not_depend_on_license(self):
        close = ADAPTER.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        visible = GOVERNOR.split("bool ValidateVisiblePosition", 1)[1].split("bool ReleasePreSend", 1)[0]
        self.assertNotIn("STR1_LocalLicenseIsActive", close)
        self.assertNotIn("STR1_LocalLicenseIsActive", visible)

    def test_license_product_entitlements_are_cached_at_initialization(self):
        self.assertIn('g_str1_license_str01=STR1_LicenseContainsProduct(products,"STR01")', LICENSE)
        self.assertIn('g_str1_license_str02=STR1_LicenseContainsProduct(products,"STR02")', LICENSE)
        self.assertIn('if(product=="STR01") return(g_str1_license_str01);', LICENSE)
        self.assertIn('if(product=="STR02") return(g_str1_license_str02);', LICENSE)


if __name__ == "__main__":
    unittest.main(verbosity=2)
