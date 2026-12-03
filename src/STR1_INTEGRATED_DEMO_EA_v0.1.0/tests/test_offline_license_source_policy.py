from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[3]
LICENSE = (ROOT / "src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Include/STR1/Access/STR1_LocalLicense.mqh").read_text(encoding="utf-8")
E0 = (ROOT / "src/STR1_DEMO_EXEC_HARNESS_v0.1.0/MQL5/Experts/STR1_DemoExecutionHarness.mq5").read_text(encoding="utf-8")
E1 = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text(encoding="utf-8")
E2 = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
E3 = (ROOT / "src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Experts/STR1_IntegratedDemoObserver.mq5").read_text(encoding="utf-8")
WORKFLOW = (ROOT / ".github/workflows/compile-mt5-native.yml").read_text(encoding="utf-8")
ISSUER = (ROOT / "tools/tickscalper_license/issue_license.py").read_text(encoding="utf-8")


class OfflineLicenseSourcePolicy(unittest.TestCase):
    def test_no_database_or_network_authorization_is_used_by_mql5(self):
        for source in (LICENSE, E0, E1, E2, E3):
            self.assertNotIn("WebRequest(", source)
            self.assertNotIn("supabase.co", source)
            self.assertNotIn("tickscalper_mt5_account_allowlist", source)
            self.assertNotIn("tickscalper_mt5_authorization_audit", source)

    def test_mql_license_uses_windows_cryptoapi_and_rsa_public_key_signature(self):
        for token in ("CryptAcquireContextW", "CryptImportKey", "CryptCreateHash",
                      "CryptHashData", "CryptVerifySignatureW", "0x0000800C",
                      "STR1_LICENSE_RSA_BYTES", "LICENSE_SIGNATURE_INVALID"):
            self.assertIn(token, LICENSE)
        self.assertIn('#import "advapi32.dll"', LICENSE)
        self.assertIn("3072", LICENSE)
        self.assertIn("STR1_LICENSE_KEY_ID", LICENSE)

    def test_per_account_license_is_bound_to_login_broker_server_and_demo_mode(self):
        for token in ("account_login", "company", "server", "account_mode",
                      "LICENSE_IS_BOUND_TO_DIFFERENT_MT5_LOGIN",
                      "LICENSE_BROKER_OR_ACCOUNT_MODE_MISMATCH",
                      "ACCOUNT_TRADE_MODE_DEMO", "Tickmill-Demo"):
            self.assertIn(token, LICENSE)

    def test_utc_validity_and_clock_rollback_are_enforced_by_timer(self):
        self.assertIn("valid_from_epoch", LICENSE)
        self.assertIn("expires_at_epoch", LICENSE)
        self.assertIn("TimeGMT()", LICENSE)
        self.assertIn("LOCAL_CLOCK_ROLLBACK_DETECTED", LICENSE)
        self.assertIn("STR1_LocalLicenseRefresh", E0)
        self.assertIn("STR1_LocalLicenseRefresh", E3)

    def test_e0_license_is_loaded_once_and_order_path_uses_only_cached_state(self):
        validator = E0.split("bool ValidateInputs", 1)[1].split("void SubmitOneOrder", 1)[0]
        self.assertIn('STR1_LocalLicenseInitialize(InpAccountLoginConfirmation,"E0_TEST",reason)', validator)
        submit = E0.split("void SubmitOneOrder()", 1)[1].split("bool HasOwnedPendingOrder()", 1)[0]
        self.assertNotIn("STR1_LocalLicenseInitialize", submit)
        self.assertNotIn("CryptVerifySignature", submit)
        self.assertNotIn("FileOpen", submit)
        self.assertNotIn("WebRequest", submit)

    def test_e1_e2_use_only_in_memory_product_entitlement(self):
        self.assertIn("STR1_LocalLicenseIsActiveFor(auth_product)", E1)
        self.assertIn("STR1_LocalLicenseIsActiveFor(auth_product)", E2)
        for source in (E1, E2):
            self.assertNotIn("CryptVerifySignature", source)
            self.assertNotIn("WebRequest", source)
            self.assertNotIn("STR1_LICENSE_PAYLOAD_PATH", source)
        self.assertNotIn("FileOpen", E1)

    def test_position_close_and_reconciliation_do_not_depend_on_license_status(self):
        close = E1.split("bool CloseOwnedPositionOnce", 1)[1].split("bool ReleaseAfterFlatHistory", 1)[0]
        visible = E2.split("bool ValidateVisiblePosition", 1)[1].split("bool ReleasePreSend", 1)[0]
        self.assertNotIn("STR1_LocalLicenseIsActive", close)
        self.assertNotIn("STR1_LocalLicenseIsActive", visible)

    def test_e3_uses_local_license_before_creating_run_or_terminal_lease(self):
        init = E3.split("int OnInit(void)", 1)[1].split("void OnDeinit", 1)[0]
        check = init.index('STR1_LocalLicenseInitialize(InpAuthorizedAccountNumber,"E3_OBSERVER",authorization_reason)')
        self.assertLess(check, init.index("AcquireLock()"))
        self.assertLess(check, init.index('FolderCreate("TickScalper")'))
        self.assertIn("STR1_LocalLicenseIsActive()", E3)

    def test_static_account_ids_are_absent_from_distributable_mql5_source(self):
        ids = ("25397846", "25397488", "25397487", "25397446", "25398651", "25399329", "25399270")
        for source in (LICENSE, E0, E1, E2, E3):
            for login in ids:
                self.assertNotIn(login, source)

    def test_issuer_creates_a_signed_per_account_file_pair(self):
        self.assertIn("canonical_payload", ISSUER)
        self.assertIn("account_login", ISSUER)
        self.assertIn("expires_at_epoch", ISSUER)
        self.assertIn("signature_be[::-1]", ISSUER)
        self.assertIn("out_dir / \"license.lic\"", ISSUER)
        self.assertIn("out_dir / \"license.sig\"", ISSUER)

    def test_ci_compiles_the_license_probe_and_checks_windows_cryptoapi(self):
        self.assertIn("STR1_LocalLicense_CompileProbe.mq5", WORKFLOW)
        self.assertIn("test_cryptoapi_interop.ps1", WORKFLOW)
        self.assertIn("build-artifacts/Access", WORKFLOW)


if __name__ == "__main__":
    unittest.main(verbosity=2)
