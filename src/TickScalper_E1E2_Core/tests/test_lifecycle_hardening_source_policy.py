"""Source-policy checks binding the 2026-12-29 E1/E2 hardening to the MQL5 source.

These read the committed MQL5/PowerShell/YAML text. They are not compilation
and not broker evidence.
"""
from __future__ import annotations

import re
import unittest
from pathlib import Path

CORE = Path(__file__).resolve().parents[1]
REPO = CORE.parents[1]
EXE = CORE / "MQL5/Include/STR1/Execution"
ADAPTER = (EXE / "STR1_PendingStopLimitAdapter.mqh").read_text(encoding="utf-8")
JOURNAL = (EXE / "STR1_PendingOrderJournal.mqh").read_text(encoding="utf-8")
GOVERNOR = (EXE / "STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
CONTRACTS = (EXE / "STR1_ExecutionContracts.mqh").read_text(encoding="utf-8")
HARNESS = (CORE / "MQL5/Experts/TickScalper_E1_StopLimit_DemoHarness.mq5").read_text(encoding="utf-8")
WORKFLOW = (REPO / ".github/workflows/tickscalper-e1-stop-limit-lifecycle.yml").read_text(encoding="utf-8")
COMPILE_PS1 = (REPO / "tools/ci/Invoke-MetaEditorCompile.ps1").read_text(encoding="utf-8")


def section(text: str, start: str, end: str) -> str:
    return text.split(start, 1)[1].split(end, 1)[0]


def code(text: str) -> str:
    """Drop // comments so prose cannot satisfy or violate a policy check."""
    return "\n".join(line.split("//", 1)[0] for line in text.splitlines())


SUBMIT = section(ADAPTER, "bool SubmitPendingStopLimitOnce", "bool CancelPendingOrderOnce")
CANCEL = section(ADAPTER, "bool CancelPendingOrderOnce", "bool ReconcilePendingOrder")
RECONCILE = section(ADAPTER, "bool ReconcilePendingOrder", "bool ReconcileAll")
RECONCILE_ALL = ADAPTER.split("bool ReconcileAll", 1)[1]


class ReconciliationHasNoBrokerSideEffects(unittest.TestCase):
    def test_reconciliation_never_sends_or_cancels(self):
        for forbidden in ("OrderSend(", "OrderSendAsync", "CancelPendingOrderOnce(",
                          "TRADE_ACTION_REMOVE", "TRADE_ACTION_DEAL", "TRADE_ACTION_SLTP",
                          "TRADE_ACTION_MODIFY", "PositionClose"):
            self.assertNotIn(forbidden, code(RECONCILE), forbidden)
            self.assertNotIn(forbidden, code(RECONCILE_ALL), forbidden)

    def test_partial_remainder_requires_operator_cancel(self):
        self.assertIn("PARTIAL_FILL_REMAINDER_ACTIVE_OPERATOR_CANCEL_REQUIRED_KEEP_FULL_RISK_RESERVATION", RECONCILE)
        self.assertIn('EnableMasterKillSwitch("STOP_LIMIT_PARTIAL_FILL_REQUIRES_RECONCILIATION"', RECONCILE)

    def test_exactly_one_order_send_in_submit_and_one_remove_in_cancel(self):
        self.assertEqual(SUBMIT.count("STR1_SendToBroker("), 1)
        self.assertEqual(CANCEL.count("STR1_SendToBroker("), 1)
        self.assertEqual(CANCEL.count("TRADE_ACTION_REMOVE"), 1)
        self.assertEqual(ADAPTER.count("STR1_SendToBroker("), 2)
        self.assertNotIn("for(", SUBMIT.split("STR1_SendToBroker(", 1)[1])
        self.assertNotIn("while(", SUBMIT)
        self.assertNotIn("Sleep(", ADAPTER)
        build = section(ADAPTER, "bool BuildPendingRequest", "void LatchUnknownAndHalt")
        for required in ("request.action=TRADE_ACTION_PENDING", "ORDER_TYPE_BUY_STOP_LIMIT:ORDER_TYPE_SELL_STOP_LIMIT",
                         "request.type_filling=ORDER_FILLING_RETURN", "request.type_time=ORDER_TIME_SPECIFIED",
                         "request.sl=intent.stop_loss_price", "request.stoplimit=intent.pending_limit_price"):
            self.assertIn(required, build, required)
        self.assertNotIn("ORDER_FILLING_IOC", ADAPTER)
        self.assertNotIn("ORDER_FILLING_FOK", ADAPTER)


class SendingRecovery(unittest.TestCase):
    def test_restart_in_sending_moves_to_unknown_before_evidence(self):
        block = section(RECONCILE, "if(record.state==STR1_PENDING_SENDING)", "datetime now=TimeTradeServer();")
        self.assertIn('"PENDING_RESTART_WHILE_SENDING_OUTCOME_UNKNOWN"', block)
        self.assertIn("journal.Update(intent_id,STR1_PENDING_UNKNOWN_HALTED", block)
        self.assertLess(RECONCILE.index("if(record.state==STR1_PENDING_SENDING)"),
                        RECONCILE.index("FindActiveOrder("))
        self.assertNotIn("OrderSend", code(block))


class ProtectedCloseRelease(unittest.TestCase):
    def test_absence_is_checked_before_ownership_revalidation(self):
        block = section(RECONCILE, "if(record.state==STR1_PENDING_PROTECTED)", "if(record.state==STR1_PENDING_SENDING)")
        self.assertIn("AccountBoundToPolicy(policy", block)
        self.assertLess(block.index("PositionSelectByTicket(record.position_ticket)"),
                        block.index("ValidateVisiblePosition("))
        # Release now goes through the durable protocol (ledger commit, then journal).
        self.assertIn("CommitReleaseThenJournal(", block)
        self.assertLess(block.index("STR1_RELEASE_KIND_FLAT_POSITION"), block.index("STR1_PENDING_CLOSED_CONFIRMED"))


class CancellationIdentity(unittest.TestCase):
    def test_cancel_requires_policy_account_and_exact_active_order(self):
        self.assertIn("const STR1_RiskPolicy &policy", CANCEL.split(")", 1)[0] + CANCEL.split("{", 1)[0])
        send = CANCEL.index("STR1_SendToBroker(")
        for guard in ("TradePermissions(reason)", "AccountBoundToPolicy(policy,reason)",
                      "record.risk_policy_id!=policy.policy_id", "ActiveOrderMatches(record.order_ticket",
                      "journal.Update(intent_id,STR1_PENDING_CANCEL_REQUESTED"):
            self.assertLess(CANCEL.index(guard), send, guard)
        self.assertIn("record.state!=STR1_PENDING_WORKING", CANCEL)

    def test_account_binding_helper_is_exact_and_demo_only(self):
        helper = section(ADAPTER, "bool AccountBoundToPolicy", "void LatchUnknownAndHalt")
        for field in ("ACCOUNT_TRADE_MODE_DEMO", "ACCOUNT_LOGIN", "ACCOUNT_COMPANY",
                      "ACCOUNT_SERVER", "ACCOUNT_CURRENCY", "MQL_TESTER"):
            self.assertIn(field, helper)

    def test_harness_passes_policy_to_cancel(self):
        self.assertIn("g_adapter.CancelPendingOrderOnce(InpCancelIntentId,policy,", HARNESS)


class JournalDurability(unittest.TestCase):
    def test_short_write_is_rejected(self):
        append = section(JOURNAL, "bool AppendSnapshot", "void CopyIntentToRecord")
        self.assertIn("written<expected", append)
        self.assertIn("PENDING_JOURNAL_APPEND_WRITE_FAILED_OR_SHORT", append)

    def test_lock_acquisition_is_bounded_local_and_exclusive(self):
        attempts = int(re.search(r"#define STR1_FILE_LOCK_ATTEMPTS (\d+)", CONTRACTS).group(1))
        delay = int(re.search(r"#define STR1_FILE_LOCK_RETRY_MS (\d+)", CONTRACTS).group(1))
        self.assertLessEqual(attempts, 5)
        self.assertLessEqual(delay * (attempts - 1), 100)
        for text in (JOURNAL, GOVERNOR):
            begin = section(text, "bool AcquireLock" if text is GOVERNOR else "bool BeginTransaction",
                            "void EndTransaction")
            self.assertIn("attempt<STR1_FILE_LOCK_ATTEMPTS", begin)
            self.assertNotIn("FILE_SHARE", code(begin))
            self.assertNotIn("OrderSend", code(begin))
        self.assertEqual(JOURNAL.count("Sleep("), 1)
        self.assertEqual(GOVERNOR.count("Sleep("), 2)
        marker = section(GOVERNOR, "bool WriteMarker", 'string MarkerContent')
        self.assertIn("attempt<STR1_FILE_LOCK_ATTEMPTS", marker)
        self.assertIn("Sleep(STR1_FILE_LOCK_RETRY_MS)", marker)

    def test_journal_transition_table_keeps_terminal_states_final(self):
        body = section(JOURNAL, "bool ValidTransition", "bool SameImmutableFields")
        tail = body.split("case STR1_PENDING_CANCELLED_NO_FILL:", 1)[1]
        self.assertIn("return false;", tail.split("}", 1)[0])


class HarnessSafetyBoundaries(unittest.TestCase):
    def test_defaults_and_gates_unchanged(self):
        for guard in ("InpAction=STR1_DEMO_OBSERVE_ONLY", "InpExpectedAccountLogin=0",
                      "InpArmManualAction=false", 'InpOperatorConfirmation=""',
                      "InpEnablePeriodicReconciliation=false", "InpRiskMasterEnabled=false",
                      '#define STR1_DEMO_ARM_PHRASE "I_APPROVE_ONE_TICKMILL_DEMO_STOP_LIMIT_ORDER"',
                      '#define STR1_DEMO_CANCEL_PHRASE "I_APPROVE_ONE_TICKMILL_DEMO_CANCEL"',
                      "#define STR1_DEMO_MAX_PENDING_LIFETIME_SECONDS 300",
                      'AccountInfoString(ACCOUNT_SERVER)!="Tickmill-Demo"'):
            self.assertIn(guard, HARNESS, guard)
        self.assertEqual(HARNESS.count("MessageBox("), 4)  # submit, cancel, close at the loss cap, reconcile
        self.assertIn("MB_YESNO", HARNESS)

    def test_single_instance_lock(self):
        acquire = section(HARNESS, "bool AcquireSingleInstanceLock", "void ReleaseSingleInstanceLock")
        self.assertIn("FILE_COMMON", acquire)
        self.assertNotIn("FILE_SHARE", acquire)
        oninit = section(HARNESS, "int OnInit()", "void OnTimer()")
        self.assertLess(oninit.index("AcquireSingleInstanceLock("), oninit.index("g_governor.Init("))
        self.assertIn("ReleaseSingleInstanceLock();", section(HARNESS, "void OnDeinit", "//+---"))

    def test_no_account_login_or_secret_in_logs(self):
        for call in re.findall(r"Print\((.*?)\);", HARNESS, flags=re.S):
            self.assertNotIn("ACCOUNT_LOGIN", call)
            self.assertNotIn("InpExpectedAccountLogin", call)
        for box in re.findall(r"MessageBox\((.*?)MB_YESNO", HARNESS, flags=re.S):
            self.assertNotIn("ACCOUNT_LOGIN", box)
            self.assertNotIn("InpExpectedAccountLogin", box)

    def test_harness_has_no_strategy_close_or_modify_paths(self):
        for forbidden in ("OrderSend(", "TRADE_ACTION_SLTP", "TRADE_ACTION_DEAL", "PositionClose",
                          "STR1_STR01", "STR1_STR02", "ClearMasterKillSwitch", "RebindAccountRiskPolicy"):
            self.assertNotIn(forbidden, HARNESS, forbidden)


class BuildProvenance(unittest.TestCase):
    def test_workflow_uses_evidence_grade_compile_verdict(self):
        # 4 calls (probe, harness, release-protocol fault-injection script, and one
        # loop over the persistence, lifecycle, harness and policy setup scripts) + path filter
        self.assertEqual(WORKFLOW.count("Invoke-MetaEditorCompile.ps1"), 5)
        for name in ("STR1_PersistenceIntegrity_FaultInjectionTests", "STR1_Lifecycle_FaultInjectionTests",
                     "STR1_HarnessActions_FaultInjectionTests", "STR1_PolicyBinding_Setup"):
            self.assertIn(f'@("{name}",', WORKFLOW)
        self.assertIn("-Source $env:FAULT_SOURCE_PATH -Ex5 $env:FAULT_EX5_PATH", WORKFLOW)
        for check in ("Remove-Item $Ex5", "LastWriteTimeUtc", "Result lines found",
                      "MetaEditor process exit code", "Exit code consistent with transcript",
                      "EX5 SHA256", "Source SHA256"):
            self.assertIn(check, COMPILE_PS1, check)
        self.assertNotIn("not used as compiler verdict", WORKFLOW)

    def test_artifact_has_manifest_tests_and_owner_instructions(self):
        for item in ("build-manifest.json", "test-results.txt", "OWNER-MT5-REQUIRED-TESTS.md",
                     "LIFECYCLE-ACCEPTANCE-MATRIX.md", "manifest-sha256.txt",
                     "Packaged harness source differs from the compiled source"):
            self.assertIn(item, WORKFLOW, item)
        for doc in ("rebuild/E1_STOP_LIMIT_LIFECYCLE/LIFECYCLE_ACCEPTANCE_MATRIX.md",
                    "rebuild/E1_STOP_LIMIT_LIFECYCLE/OWNER_MT5_REQUIRED_TESTS.md"):
            self.assertTrue((REPO / doc).exists(), doc)


if __name__ == "__main__":
    unittest.main()
