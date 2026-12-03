from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[3]
AUTH = (ROOT / "src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Include/STR1/Access/STR1_RuntimeAccountAuthorization.mqh").read_text(encoding="utf-8")
EDGE = (ROOT / "supabase/functions/tickscalper-authorize/index.ts").read_text(encoding="utf-8")
MIGRATION = (ROOT / "supabase/migrations/20261203090000_tickscalper_runtime_mt5_account_allowlist.sql").read_text(encoding="utf-8")
WORKFLOW = (ROOT / ".github/workflows/compile-mt5-native.yml").read_text(encoding="utf-8")
E0 = (ROOT / "src/STR1_DEMO_EXEC_HARNESS_v0.1.0/MQL5/Experts/STR1_DemoExecutionHarness.mq5").read_text(encoding="utf-8")
E1 = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh").read_text(encoding="utf-8")
E2 = (ROOT / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
E3 = (ROOT / "src/STR1_INTEGRATED_DEMO_EA_v0.1.0/MQL5/Experts/STR1_IntegratedDemoObserver.mq5").read_text(encoding="utf-8")


class RuntimeAccountAuthorizationTests(unittest.TestCase):
    def test_mql_client_is_https_no_cache_and_default_deny(self):
        self.assertIn("https://mviixxdgkwjbkqnsozkr.supabase.co/functions/v1/tickscalper-authorize", AUTH)
        self.assertIn('WebRequest("POST"', AUTH)
        self.assertIn("Cache-Control: no-store", AUTH)
        self.assertIn("RUNTIME_AUTH_WEBREQUEST_FAILED_", AUTH)
        self.assertIn('fields[1]!="ALLOW"', AUTH)
        self.assertIn("fields[2]!=request_id", AUTH)
        self.assertIn("fields[3]!=(string)login", AUTH)
        self.assertIn("fields[4]!=product", AUTH)
        self.assertIn("expiry<=now || expiry>now+60", AUTH)
        self.assertIn("MQLInfoInteger(MQL_TESTER)", AUTH)

    def test_no_static_account_numbers_remain_in_eas_or_execution_core(self):
        for source in (E0, E1, E2, E3, AUTH):
            for login in ("25397846", "25397488", "25397487", "25397446", "25398651", "25399329", "25399270"):
                self.assertNotIn(login, source)

    def test_all_four_runtime_products_are_supported(self):
        for product in ("STR01", "STR02", "E0_TEST", "E3_OBSERVER"):
            self.assertIn(product, AUTH)
            self.assertIn(product, EDGE)
            self.assertIn(product, MIGRATION)

    def test_edge_function_checks_account_status_identity_product_and_validity(self):
        for token in ('row.status !== "ACTIVE"', "broker_company", "broker_server", "account_mode", "allowed_products.includes(product)", "valid_from", "valid_until"):
            self.assertIn(token, EDGE)
        self.assertIn('decision: allowed ? "ALLOW" : "DENY"', EDGE)
        self.assertIn("AUTHORITY_AUDIT_WRITE_FAILED", EDGE)

    def test_public_endpoint_does_not_expose_database_service_credentials(self):
        self.assertIn("SUPABASE_SECRET_KEYS", EDGE)
        self.assertIn("SUPABASE_SERVICE_ROLE_KEY", EDGE)
        self.assertNotIn("SUPABASE_SECRET_KEYS", AUTH)
        self.assertNotIn("SUPABASE_SERVICE_ROLE_KEY", AUTH)

    def test_database_is_rls_protected_and_client_roles_have_no_grants(self):
        self.assertIn("enable row level security", MIGRATION.lower())
        self.assertIn("from public, anon, authenticated", MIGRATION.lower())
        self.assertIn("grant select on table public.tickscalper_mt5_account_allowlist to service_role", MIGRATION.lower())
        self.assertIn("grant select, insert on table public.tickscalper_mt5_authorization_audit to service_role", MIGRATION.lower())

    def test_ci_stages_shared_authorization_module_before_native_compilation(self):
        self.assertIn("STR1_RuntimeAccountAuthorization.mqh", WORKFLOW)
        self.assertIn("Include\\STR1\\Access", WORKFLOW)
        self.assertIn("build-artifacts/Access", WORKFLOW)

    def test_both_execution_gates_and_observers_use_shared_runtime_authority(self):
        self.assertIn('STR1_RuntimeAuthorizeAccount(InpAccountLoginConfirmation,"E0_TEST",reason)', E0)
        self.assertIn("STR1_RuntimeAuthorizeAccount(policy.expected_account_login,auth_product,auth_reason)", E1)
        self.assertIn("STR1_RuntimeAuthorizeAccount(policy.expected_account_login,auth_product,auth_reason)", E2)
        self.assertIn('STR1_RuntimeAuthorizeAccount(InpAuthorizedAccountNumber,"E3_OBSERVER",authorization_reason)', E3)


if __name__ == "__main__":
    unittest.main()
