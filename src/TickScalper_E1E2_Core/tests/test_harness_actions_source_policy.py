"""Checks on the native test that runs the DEMO harness on a simulated broker,
and on the harness corrections it led to (1.007).

Text checks only. What the harness does is executed by
MQL5/Scripts/STR1_HarnessActions_FaultInjectionTests.mq5.
"""
import importlib.util
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]
MQL5 = ROOT / "MQL5"
EXEC = MQL5 / "Include" / "STR1" / "Execution"
NAME = "STR1_HarnessActions_FaultInjectionTests"
HARNESS_FILE = "TickScalper_E1_StopLimit_DemoHarness.mq5"


def read(path):
    return path.read_text(encoding="utf-8")


def code(text):
    """Without comments and string contents."""
    text = re.sub(r'"(?:\\.|[^"\\])*"', '""', text)
    return re.sub(r"//[^\n]*", "", text)


def part(text, start, end):
    begin = text.index(start)
    return text[begin:text.index(end, begin)]


HARNESS = read(MQL5 / "Experts" / HARNESS_FILE)
SCRIPT = read(MQL5 / "Scripts" / (NAME + ".mq5"))
FAKE = read(EXEC / "STR1_FakeBroker.mqh")
WORKFLOW = read(REPO / ".github" / "workflows" / "tickscalper-e1-stop-limit-lifecycle.yml")


class TestOfTheHarnessItself(unittest.TestCase):
    def test_it_runs_the_production_file_and_the_simulated_broker_comes_first(self):
        includes = re.findall(r"^#include (.+)$", SCRIPT, flags=re.M)
        self.assertEqual(includes[0], "<STR1/Execution/STR1_FakeBroker.mqh>")
        self.assertEqual(includes[-1], '"../../Experts/TickScalper/%s"' % HARNESS_FILE)
        self.assertLess(SCRIPT.index("#define STR1_FAULT_INJECTION"), SCRIPT.index("#include"))

    def test_every_outside_call_of_the_harness_is_replaced(self):
        broker = dict(re.findall(r"^#define (\w+) +(Sim\w+)$", FAKE, flags=re.M))
        around = dict(re.findall(r"^#define (\w+) +(Ht\w+)$", SCRIPT, flags=re.M))
        pattern = (r"\b((?:Orders?|Positions?|History\w*|Account|Terminal|MQL|Symbol|Market)"
                   r"(?:Send|SendAsync|Check|Calc\w+|Total|Get\w+|Select\w*|Info\w+|Book\w+)"
                   r"|MessageBox|Alert|Print|Comment|SendMail|SendNotification|Event\w+Timer|TimeLocal|Symbol"
                   r"|File(?:Open|IsExist|Delete|Move|Copy)|ExpertRemove)\(")
        calls = set(re.findall(pattern, code(HARNESS)))
        self.assertIn("MessageBox", calls)
        self.assertEqual(calls - set(broker) - set(around), set())

    def test_the_broker_replacement_is_never_undone(self):
        removed = set(re.findall(r"^#undef (\w+)", SCRIPT, flags=re.M))
        self.assertEqual(removed & set(re.findall(r"^#define (\w+) +Sim\w+$", FAKE, flags=re.M)), set())
        for real in ("#import", "CTrade", "OrderSendAsync", "STR1_MARKET_ENTRY_ENABLED"):
            self.assertNotIn(real, code(SCRIPT))
        self.assertNotRegex(code(SCRIPT), r"\bOrderSend\(")

    def test_state_files_lie_in_the_test_folder(self):
        self.assertIn('StringReplace(moved,"TickScalper\\\\",STR1_FAULT_ROOT+"\\\\");', SCRIPT)
        self.assertIn("#define Init(reason)               InitForFaultTest(g_key,reason)", SCRIPT)

    def test_the_production_program_knows_nothing_of_the_test(self):
        for word in ("STR1_FAULT_INJECTION", "FakeBroker", "Ht", "Sim"):
            self.assertNotRegex(code(HARNESS), r"\b%s" % word)

    def test_every_result_says_it_is_simulated(self):
        self.assertIn('" | SIMULATED_BROKER: "+what', SCRIPT)

    def test_runner_and_workflow_execute_exactly_this_suite(self):
        spec = importlib.util.spec_from_file_location("runner", REPO / "tools" / "ci" / "run_offline_fault_injection.py")
        runner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runner)
        self.assertEqual(set(re.findall(r'g_case="(H\d+_\w+)";', SCRIPT)), set(runner.SUITES[NAME]))
        self.assertEqual(sum(runner.SUITES[NAME].values()), 135)
        self.assertEqual(runner.HARNESS_SOURCE, HARNESS_FILE)
        for needed in ('"%s","STR1_PolicyBinding_Setup")' % NAME, '@("%s","simulated-harness")' % NAME,
                       "--suite %s --prefix simulated-harness" % NAME, "simulated-harness-compile-verdict.txt",
                       "simulated-harness-execution-verdict.json"):
            self.assertIn(needed, WORKFLOW)


class CorrectionsOfHarness1007(unittest.TestCase):
    def test_each_start_may_carry_out_its_action(self):
        start = part(HARNESS, "int OnInit()", "void OnTimer()")
        self.assertLess(start.index("g_ready=true;"), start.index("g_action_dispatched=false;"))
        self.assertLess(start.index("g_action_dispatched=false;"), start.index("SubmitOnePendingOrder();"))
        self.assertLess(start.index("g_may_close_at_cap=false;"), start.index("SubmitOnePendingOrder();"))

    def test_enter_never_confirms(self):
        self.assertEqual(HARNESS.count("MessageBox("), 4)
        self.assertEqual(HARNESS.count("MB_DEFBUTTON2"), 4)

    def test_no_order_without_a_deviation_for_the_closing_request(self):
        submit = part(HARNESS, "void SubmitOnePendingOrder(", "void CancelOnePendingOrder(")
        self.assertLess(submit.index("InpPolicyMaxEntryDeviationPoints<=0"), submit.index("UseChart("))
        self.assertIn("deviation_ok &&", part(HARNESS, "void PreflightOnly(", "void ReportPersistenceState("))

    def test_an_overdue_order_can_be_cancelled_and_nothing_wider(self):
        cancel = part(HARNESS, "void CancelOnePendingOrder(", "void ReconcileClosedPosition(")
        reason = "PENDING_ORDER_STILL_ACTIVE_AFTER_ITS_EXPIRY_OPERATOR_CANCEL_REQUIRED"
        self.assertIn('reconcile_reason=="%s"' % reason, cancel)
        self.assertIn(reason, read(EXEC / "STR1_PendingStopLimitAdapter.mqh"))
        self.assertIn("if(!safe_working_order && !verified_partial_remainder && !overdue_order)", cancel)
        self.assertEqual(cancel.count("CancelPendingOrderOnce("), 1)

    def test_an_interruption_only_tells(self):
        guard = part(HARNESS, "void GuardChartLoss(", "void RunReconciliation(")
        stopped = part(guard, "if(!ExactTickmillDemoPin(pin))", "if(g_interrupted_alert_given)\n     {\n      g_interrupted")
        self.assertIn("return;", stopped)
        self.assertNotIn("g_protection", stopped)


class OwnerProgramme(unittest.TestCase):
    TEXT = read(REPO / "rebuild" / "E1_STOP_LIMIT_LIFECYCLE" / "DEMO_ACCEPTANCE_PROGRAMME.md")
    FIELDS = ("Objective", "Preconditions", "Terminal and account state", "Owner action", "Expected result",
              "Evidence", "Fails if", "Recovery", "Can it send, change or cancel a broker order?", "Separate approval")

    def test_every_test_has_every_field(self):
        tests = dict(re.findall(r"^### ([TP]\d+b?) — [^\n]*\n(.*?)(?=^#|\Z)", self.TEXT, flags=re.M | re.S))
        self.assertEqual(set(tests), {"T%d" % n for n in range(1, 19)} | {"T2b", "P0", "P1", "P2", "P3"})
        for name, text in tests.items():
            rows = re.findall(r"^\| \*\*(.+?)\*\* \| (.*) \|$", text, flags=re.M)
            self.assertEqual(tuple(row[0] for row in rows), self.FIELDS, name)
            self.assertTrue(all(len(row[1].strip()) > 1 for row in rows), name)

    def test_quoted_log_texts_exist_in_the_code(self):
        code_text = "".join(read(path) for path in MQL5.rglob("*.mq*"))
        words = set(re.findall(r"\b[A-Z]{2,}(?:_[A-Z0-9]{2,})+\b", " ".join(re.findall(r"`([^`\n]+)`", self.TEXT))))
        documents = {path.stem for path in (REPO / "rebuild" / "E1_STOP_LIMIT_LIFECYCLE").glob("*.md")}
        # Written with a placeholder in the document or by the terminal itself.
        self.assertEqual({w for w in words - documents if w not in code_text}, set())


if __name__ == "__main__":
    unittest.main()
