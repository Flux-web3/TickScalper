"""Source-policy pins for defects D9-D14 and D16-D19, the setup tool and T3.

The behaviour itself is executed by the native script
MQL5/Scripts/STR1_PersistenceIntegrity_FaultInjectionTests.mq5. Python cannot
run MQL5; these tests pin what a behaviour test cannot see, such as which code
exists at all, who calls it and in which order.
"""
import importlib.util
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]
MQL5 = ROOT / "MQL5"
EXEC = MQL5 / "Include" / "STR1" / "Execution"


def read(path):
    return path.read_text(encoding="utf-8")


CONTRACTS = read(EXEC / "STR1_ExecutionContracts.mqh")
GOVERNOR = read(EXEC / "STR1_AccountRiskGovernor.mqh")
JOURNAL = read(EXEC / "STR1_PendingOrderJournal.mqh")
ADAPTER = read(EXEC / "STR1_PendingStopLimitAdapter.mqh")
MARKET = read(EXEC / "STR1_ExecutionAdapter.mqh")
AUDIT = read(EXEC / "STR1_SetupAudit.mqh")
SETUP = read(EXEC / "STR1_PolicySetup.mqh")
SETUP_SCRIPT = read(MQL5 / "Scripts" / "STR1_PolicyBinding_Setup.mq5")
HARNESS = read(MQL5 / "Experts" / "TickScalper_E1_StopLimit_DemoHarness.mq5")
NATIVE = read(MQL5 / "Scripts" / "STR1_PersistenceIntegrity_FaultInjectionTests.mq5")


def body(text, signature):
    """One class method or global function, up to its closing brace."""
    start = text.index(signature)
    indent = re.search(r"[ ]*$", text[:start]).group()
    close = "\n" + ("     }" if indent else "  }") + "\n"
    return text[start:text.index(close, start)]


def code(text):
    return re.sub(r"//[^\n]*", "", text)


class StrictReading(unittest.TestCase):
    def test_both_loaders_use_the_strict_reader_only(self):
        for text, name in ((GOVERNOR, "bool ReplayLedger("), (JOURNAL, "bool LoadRecords(")):
            loader = body(text, name)
            self.assertIn("STR1_ReadStrictRecords(", loader)
            for lenient in ("FileReadString", "FileIsEnding", "continue; // blank"):
                self.assertNotIn(lenient, loader)

    def test_empty_is_accepted_only_with_setup_evidence(self):
        self.assertIn("EmptyLedgerProven(detail)", body(GOVERNOR, "bool ReplayLedger("))
        self.assertIn("STR1_SetupEvidence(", body(GOVERNOR, "bool EmptyLedgerProven("))
        self.assertIn("STR1_BrokerShowsNoActivitySince(", body(GOVERNOR, "bool EmptyLedgerProven("))
        self.assertIn("STR1_SetupEvidence(", body(JOURNAL, "bool LoadRecords("))

    def test_missing_files_are_refused_before_any_file_is_opened(self):
        for text in (GOVERNOR, JOURNAL):
            begin = body(text, "bool BeginTransaction(")
            self.assertLess(begin.index("FileIsExist("), begin.index("FileOpen("))
            # And once more under the lock.
            lock = "AcquireLock(lock_handle" if text is GOVERNOR else "FileOpen(m_lock_path"
            self.assertGreater(begin.rindex("FileIsExist("), begin.index(lock))

    def test_reader_never_writes(self):
        for call in ("FileWrite", "FileDelete", "FileMove", "FILE_WRITE"):
            self.assertNotIn(call, code(AUDIT))


class Creation(unittest.TestCase):
    def test_only_the_setup_code_creates_setup_and_first_policy_files(self):
        for path in list(MQL5.rglob("*.mq5")) + list(MQL5.rglob("*.mqh")):
            if "FaultInjectionTests" in path.name or path.name == "STR1_FaultTestAccount.mqh":
                continue
            if path.name in ("STR1_PolicySetup.mqh", "STR1_PolicyBinding_Setup.mq5"):
                continue
            self.assertNotIn("CSTR1PolicySetup", read(path), path.name)
            self.assertNotIn("STR1_PolicySetup.mqh", code(read(path)), path.name)

    def test_setup_cannot_trade_clear_rebind_delete_or_overwrite(self):
        for text in (SETUP, SETUP_SCRIPT):
            for forbidden in ("OrderSend", "OrderCheck", "CTrade", "ClearMasterKillSwitch",
                              "RebindAccountRiskPolicy", "FileDelete", "FILE_REWRITE", "FolderClean",
                              "Adapter", "AccountRiskGovernor", "EnableMasterKillSwitch"):
                self.assertNotIn(forbidden, code(text))
        self.assertEqual(SETUP.count("FileMove("), 1)

    def test_setup_script_supplies_no_values_and_defaults_to_preview(self):
        self.assertIn("InpMode=STR1_SETUP_PREVIEW;", SETUP_SCRIPT)
        self.assertIn("InpExpectedAccountLogin=0;", SETUP_SCRIPT)
        self.assertIn("InpIDeclareAccountNeverUsedByStr1=false;", SETUP_SCRIPT)
        for name in ("InpPolicyId", "InpTypedFingerprint", "InpTypedPhrase"):
            self.assertRegex(SETUP_SCRIPT, name + r'="";')
        group = SETUP_SCRIPT.split('input group "02', 1)[1].split("void OnStart", 1)[0]
        numbers = re.findall(r"^input (?:double|int) +(\w+)=([-\d.]+);", group, flags=re.M)
        self.assertEqual(len(numbers), 13)
        for name, value in numbers:
            self.assertEqual(float(value), -1.0, name)

    def test_setup_script_shows_then_confirms_then_commits(self):
        start = body(SETUP_SCRIPT, "void OnStart()")
        order = [start.index(token) for token in ("setup.Check(", "setup.Describe(", "InpMode!=STR1_SETUP_COMMIT",
                                                  "setup.Confirmed(", "MessageBox(", "MB_DEFBUTTON2", "setup.Commit(")]
        self.assertEqual(order, sorted(order))

    def test_commit_writes_intent_first_and_audit_last(self):
        commit = body(SETUP, "bool CommitUnderInstanceLock(")
        order = [commit.index("CreateNewFile(paths." + name) for name in ("intent", "ledger", "journal", "policy", "audit")]
        self.assertEqual(order, sorted(order))


class Halt(unittest.TestCase):
    def test_session_latch_is_reset_only_by_a_completed_operator_clear(self):
        resets = [m.start() for m in re.finditer(r"m_session_halt=false;", GOVERNOR)]
        self.assertEqual(len(resets), 2)  # constructor and CommitOperatorClear
        clear = body(GOVERNOR, "bool CommitOperatorClear(")
        self.assertIn("m_session_halt=false;", clear)
        self.assertIn("m_session_halt", body(GOVERNOR, "bool KillSwitchExists("))

    def test_clear_order_leaves_no_moment_without_a_stored_halt(self):
        clear = body(GOVERNOR, "bool CommitOperatorClear(")
        order = [clear.index(token) for token in (
            'AppendHaltEvent(ledger_handle,"HALT","OPERATOR_CLEAR_STARTED"', "ClaimMarker(m_kill_path",
            "ClaimMarker(m_halt_path", 'AppendHaltEvent(ledger_handle,"CLEAR"', "LoadLedger(",
            "MarkerPresentOrUnknown(m_kill_path)", "MarkerPresentOrUnknown(m_halt_path)",
            "FileDelete(m_kill_path", "FileDelete(m_halt_path", "m_session_halt=false")]
        self.assertEqual(order, sorted(order))
        operator = body(GOVERNOR, "bool ClearMasterKillSwitch(")
        self.assertLess(operator.index("MarkerContent(m_kill_path)"), operator.index("BeginTransaction("))
        # Only a marker already renamed, compared and replaced by CLEAR is deleted.
        self.assertNotRegex(GOVERNOR, r"FileDelete\((m_kill_path|m_halt_path),")
        self.assertEqual(GOVERNOR.count("CommitOperatorClear(ledger_handle"), 1)

    def test_no_program_calls_the_clear_or_the_rebind(self):
        for path in list(MQL5.rglob("*.mq5")) + list(MQL5.rglob("*.mqh")):
            if path.name in ("STR1_AccountRiskGovernor.mqh", "STR1_PersistenceIntegrity_FaultInjectionTests.mq5",
                             "STR1_Lifecycle_FaultInjectionTests.mq5"):
                continue
            for call in ("ClearMasterKillSwitch(", "RebindAccountRiskPolicy("):
                self.assertNotIn(call, code(read(path)), path.name)

    def test_every_submission_path_marks_submitted_before_the_send(self):
        for text, name in ((ADAPTER, "bool SubmitPendingStopLimitOnce("), (MARKET, "bool SubmitMarketOnce(")):
            submit = body(text, name)
            self.assertLess(submit.index("ValidateReservedIntent("), submit.index("MarkSubmitted("))
            self.assertLess(submit.index("MarkSubmitted("), submit.index("STR1_SendToBroker("))


class SubmissionGate(unittest.TestCase):
    def test_nothing_stands_between_the_last_halt_check_and_the_send(self):
        for text, name in ((ADAPTER, "bool SubmitPendingStopLimitOnce("), (MARKET, "bool SubmitMarketOnce(")):
            submit = code(body(text, name))
            self.assertLess(submit.index("MarkSubmitted("), submit.index("governor.BeginBrokerSubmission("))
            tail = submit.split("governor.BeginBrokerSubmission(", 1)[1]
            between = tail.split("return false;", 1)[1].split("STR1_SendToBroker(", 1)[0]
            self.assertEqual(re.sub(r"\s+", "", between),
                             "}MqlTradeResultresult;ZeroMemory(result);ulongsend_start=GetMicrosecondCount();boolpermitted=false;boolapi_ok=")
            self.assertRegex(tail, r"bool api_ok=STR1_SendToBroker\(request,result,permitted\);\s*governor\.EndBrokerSubmission\(\);")

    def test_the_gate_holds_the_account_lock_and_looks_at_halt_last(self):
        gate = code(body(GOVERNOR, "bool BeginBrokerSubmission("))
        self.assertIn("BeginTransaction(m_gate_lock,m_gate_ledger,reason)", gate)
        self.assertEqual(gate.count("EndBrokerSubmission("), 1)  # only when refused
        check = code(body(GOVERNOR, "bool SubmissionStillAllowed("))
        self.assertLess(check.index("LoadLedger("), check.index("KillSwitchExists()"))
        self.assertLess(check.index("STR1_RESERVATION_SUBMITTED"), check.index("KillSwitchExists()"))
        self.assertEqual(re.sub(r"\s+", "", check.rsplit("return false;", 1)[1]), "}STR1_CRASH_POINT(44)returntrue;")

    def test_only_a_refusal_by_this_instance_releases_a_submitted_row(self):
        release = body(GOVERNOR, "bool ReleaseRefusedAtGate(")
        self.assertLess(release.index("m_gate_refused_intent!=intent_id"), release.index("ReleaseSubmittedWithoutExposure("))
        self.assertEqual(GOVERNOR.count("m_gate_refused_intent=intent_id;"), 1)
        self.assertEqual(code(GOVERNOR).count("ReleaseSubmittedWithoutExposure("), 3)  # definition and two callers


class SimulatedBroker(unittest.TestCase):
    FAKE = read(EXEC / "STR1_FakeBroker.mqh")
    SCRIPT = read(MQL5 / "Scripts" / "STR1_Lifecycle_FaultInjectionTests.mq5")
    API = (r"\b((?:Order|Orders|Position|Positions|History\w*|Account|Terminal|MQL|Symbol|Market)"
           r"(?:Send|SendAsync|Check|Calc\w+|Total|Get\w+|Select\w*|Info\w+|Book\w+))\(")

    def test_every_terminal_call_of_production_code_is_replaced(self):
        replaced = dict(re.findall(r"^#define (\w+) +(Sim\w+)$", self.FAKE, flags=re.M))
        for name, target in replaced.items():
            self.assertEqual(target, "Sim" + name)
        for path in EXEC.glob("*.mqh"):
            if path.name == "STR1_FakeBroker.mqh":
                continue
            text = code(read(path))
            for call in set(re.findall(self.API, text)):
                self.assertIn(call, replaced, path.name + " calls " + call)
            for other in ("CTrade", "#import", "OrderSendAsync", "#undef"):
                self.assertNotIn(other, text, path.name)

    def test_the_macros_precede_all_production_code(self):
        includes = re.findall(r"#include <STR1/Execution/(\w+)\.mqh>", self.SCRIPT)
        self.assertEqual(includes[0], "STR1_FakeBroker")
        self.assertNotIn("#include", self.FAKE)
        for text in (self.FAKE, self.SCRIPT):
            for real in ("#undef", "#import", "CTrade", "OrderSendAsync"):
                self.assertNotIn(real, code(text))
        self.assertNotRegex(code(self.FAKE + self.SCRIPT), r"(?<!Sim)\bOrderSend\(")

    def test_no_other_program_can_include_it_and_it_is_empty_without_the_seam(self):
        for path in list(MQL5.rglob("*.mq5")) + list(MQL5.rglob("*.mqh")):
            if path.name not in ("STR1_Lifecycle_FaultInjectionTests.mq5", "STR1_HarnessActions_FaultInjectionTests.mq5",
                                 "STR1_StrategySignal_FaultInjectionTests.mq5"):
                self.assertNotRegex(read(path), r"#include.*STR1_FakeBroker", path.name)
        outside = re.sub(r"#ifdef STR1_FAULT_INJECTION.*#endif // STR1_FAULT_INJECTION", "", self.FAKE, flags=re.S)
        left = [line for line in outside.splitlines() if line.strip() and not line.startswith("//")]
        self.assertEqual(left, ["#ifndef STR1_FAKE_BROKER_MQH", "#define STR1_FAKE_BROKER_MQH", "#endif // STR1_FAKE_BROKER_MQH"])

    def test_only_the_simulated_test_turns_market_entry_on(self):
        using = [path.name for path in MQL5.rglob("*.mq[5h]")
                 if re.search(r"^\s*#define\s+STR1_MARKET_ENTRY_ENABLED\b", read(path), flags=re.M)]
        self.assertEqual(using, ["STR1_Lifecycle_FaultInjectionTests.mq5"])
        entry = body(read(EXEC / "STR1_ExecutionAdapter.mqh"), "bool SubmitMarketOnce(")
        self.assertLess(entry.index("STR1_MarketEntryEnabled()"), entry.index("STR1_SendToBroker("))

    def test_every_result_says_it_is_simulated(self):
        self.assertIn('" | SIMULATED_BROKER: "+what', self.SCRIPT)


class Consistency(unittest.TestCase):
    def test_reconcile_all_succeeds_only_after_the_final_check(self):
        reconcile = body(ADAPTER, "bool ReconcileAll(")
        self.assertEqual(reconcile.count("CheckPersistenceConsistency("), 2)
        last = reconcile.rindex("CheckPersistenceConsistency(")
        self.assertNotIn("return true", reconcile[:last])

    def test_submit_and_cancel_check_before_acting(self):
        submit = body(ADAPTER, "bool SubmitPendingStopLimitOnce(")
        self.assertLess(submit.index("PersistenceReadyForSubmission("), submit.index("StorePrepared("))
        cancel = body(ADAPTER, "bool CancelPendingOrderOnce(")
        self.assertLess(cancel.index("CheckPersistenceConsistency("), cancel.index("STR1_SendToBroker("))

    def test_the_check_never_releases_or_writes_a_record(self):
        check = body(ADAPTER, "int CheckPersistenceConsistency(") + body(ADAPTER, "void HaltIfInconsistent(") \
            + body(ADAPTER, "bool PersistenceReadyForSubmission(")
        for forbidden in ("Release", "MarkUnknown", "Update(", "StorePrepared"):
            self.assertNotIn(forbidden, re.sub(r"STR1_RESERVATION_RELEASED|RELEASE", "", code(check)))


class Time(unittest.TestCase):
    def test_every_ledger_and_halt_append_checks_the_time_first(self):
        for name in ("bool AppendEvent(", "bool AppendHaltEvent("):
            append = body(GOVERNOR, name)
            self.assertLess(append.index("EVENT_TIME_BEFORE_PERSISTED_HISTORY"), append.index("FileWriteString("))


class HarnessGates(unittest.TestCase):
    def test_preflight_cannot_reserve_check_or_send(self):
        preflight = code(body(HARNESS, "void PreflightOnly(void)"))
        for forbidden in ("EvaluateAndReserve", "SubmitPendingStopLimitOnce", "OrderCheck(", "OrderSend(",
                          "StorePrepared", "MarkSubmitted", "CancelPendingOrderOnce"):
            self.assertNotIn(forbidden, preflight)
        self.assertIn("STR1_StopLimitGeometryValid(", preflight)

    def test_armed_submit_needs_its_own_approval_and_valid_prices_before_reserving(self):
        submit = body(HARNESS, "void SubmitOnePendingOrder(void)")
        order = [submit.index(token) for token in ("ArmedTestApproved(", "STR1_StopLimitGeometryValid(",
                                                   "PersistenceReadyForSubmission(", "EvaluateAndReserve(",
                                                   "SubmitPendingStopLimitOnce(")]
        self.assertEqual(order, sorted(order))
        self.assertIn('InpArmedTestCase="";', HARNESS)
        self.assertIn('InpArmedTestApproval="";', HARNESS)
        self.assertNotIn('"T3"', body(HARNESS, "bool ArmedTestApproved("))

    def test_persistence_state_is_reported_before_any_action(self):
        self.assertLess(HARNESS.index("   ReportPersistenceState();"), HARNESS.index("   Print(\"STR1 DEMO HARNESS MODE action="))


class NativeSuite(unittest.TestCase):
    def test_native_script_never_reaches_broker_paths(self):
        for forbidden in ("OrderSend", "OrderCheck", "CTrade", "SubmitPendingStopLimitOnce", "CancelPendingOrderOnce",
                          "ReconcilePendingOrder(", "ReconcileAll(", "PositionClose", "FileDelete"):
            self.assertNotIn(forbidden, NATIVE)

    def test_runner_expects_exactly_the_cases_in_the_script(self):
        spec = importlib.util.spec_from_file_location("runner", REPO / "tools" / "ci" / "run_offline_fault_injection.py")
        runner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runner)
        cases = set(re.findall(r'g_case="([DEST]\d+_\w+)";', NATIVE))
        self.assertEqual(cases, set(runner.SUITES[runner.INTEGRITY]))
        self.assertEqual(sum(runner.SUITES[runner.RELEASE].values()), 72)
        lifecycle = read(MQL5 / "Scripts" / "STR1_Lifecycle_FaultInjectionTests.mq5")
        self.assertEqual(set(re.findall(r'g_case="(L\d+_\w+)";', lifecycle)), set(runner.SUITES[runner.LIFECYCLE]))


if __name__ == "__main__":
    unittest.main()
