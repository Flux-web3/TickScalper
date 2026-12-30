"""Source pins for the risk cap, the run register, the witnesses and the one way to the broker.

The behaviour is executed by the native tests L21 to L30. Python cannot run
MQL5; these tests only keep the structure in place.
"""
import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]
MQL5 = ROOT / "MQL5"
EXEC = MQL5 / "Include" / "STR1" / "Execution"


def code(text):
    return re.sub(r"//[^\n]*", "", text)


def read(name):
    return code((EXEC / name).read_text(encoding="utf-8"))


def body(text, start):
    text = text[text.index(start):]
    return text[:text.index("\n     }\n")]


GOVERNOR = read("STR1_AccountRiskGovernor.mqh")
CHARTS = read("STR1_ChartRegister.mqh")
GUARD = read("STR1_ChartProtection.mqh")
GATE = read("STR1_BrokerGate.mqh")
HARNESS = code((MQL5 / "Experts" / "TickScalper_E1_StopLimit_DemoHarness.mq5").read_text(encoding="utf-8"))


class OneWayToTheBroker(unittest.TestCase):
    def test_only_the_gate_and_the_retired_e0_contain_a_send(self):
        found = {}
        for path in list(MQL5.rglob("*.mq[5h]")) + list((REPO / "src" / "TickScalper_E0").rglob("*.mq[5h]")):
            text = code(path.read_text(encoding="utf-8"))
            self.assertNotRegex(text, r"\bOrderSendAsync\b|\bCTrade\b|#import", path.name)
            n = len(re.findall(r"(?<!Sim)\bOrderSend\s*\(", text))
            if n:
                found[path.name] = n
        self.assertEqual(found, {"STR1_BrokerGate.mqh": 2, "TickScalper_E0_ExecutionProbe.mq5": 1})

    def test_the_gate_checks_before_it_sends(self):
        send = GATE[GATE.index("bool STR1_SendToBroker("):]
        self.assertLess(send.index("STR1_RequestPermitted("), send.index("OrderSend("))
        for needed in ("ACCOUNT_TRADE_MODE_DEMO", "ORDER_TYPE_BUY_STOP_LIMIT", "REQUEST_KIND_IS_NOT_PERMITTED"):
            self.assertIn(needed, GATE)

    def test_a_production_program_refuses_test_switches(self):
        self.assertLess(HARNESS.index("#define STR1_PRODUCTION_PROGRAM"), HARNESS.index("#include"))
        for switch in ("STR1_FAULT_INJECTION", "STR1_MARKET_ENTRY_ENABLED", "STR1_FakeBroker"):
            self.assertNotIn(switch, HARNESS)


class RiskPolicy(unittest.TestCase):
    def test_two_percent_is_an_input_and_twenty_percent_is_not(self):
        self.assertRegex(CHARTS, r"#define STR1_CHART_LOSS_CAP_PERCENT\s+20\.0")
        self.assertRegex(CHARTS, r"#define STR1_CHART_DEFAULT_TRADE_RISK_PERCENT\s+2\.0")
        self.assertIn("input double InpRiskPerTradePercent=STR1_CHART_DEFAULT_TRADE_RISK_PERCENT;", HARNESS)
        self.assertNotRegex(HARNESS, r"input[^;]*(Cap|LOSS_CAP)")

    def test_the_percentage_has_no_upper_limit_and_the_cap_still_binds(self):
        use = body(GOVERNOR, "bool UseChart(")
        self.assertIn("risk_percent<=0.0", use)
        self.assertNotIn("risk_percent>", use)
        self.assertIn("max_loss=MathMin(chart.start_equity*m_chart_risk_percent/100.0,cap+MathMin(0.0,net));", GOVERNOR)
        self.assertIn("EDITED, the policy value is 2%", HARNESS)

    def test_a_closing_request_that_was_sent_is_never_repeated(self):
        begin = body(GOVERNOR, "bool BeginCapClose(")
        self.assertIn("if(!last.not_sent) continue;", begin)
        self.assertLess(begin.index("if(!last.not_sent) continue;"), begin.index("m_charts.WriteClose("))
        self.assertIn("(sent?result.retcode:0)", GUARD)
        self.assertIn("NOT_REPEATED_CLOSE_BY_HAND", HARNESS)

    def test_closing_needs_a_confirmation_in_this_start(self):
        self.assertIn("bool g_may_close_at_cap=false;", HARNESS)
        self.assertEqual(HARNESS.count("g_may_close_at_cap=true;"), 2)
        for function in ("void ArmChartProtection(", "void SubmitOnePendingOrder("):
            part = HARNESS[HARNESS.index(function):]
            self.assertLess(part.index("MessageBox("), part.index("g_may_close_at_cap=true;"))
        self.assertIn("g_may_close_at_cap=false;", HARNESS[HARNESS.index("int OnInit("):])

    def test_protection_only_closes(self):
        self.assertEqual(GUARD.count("STR1_SendToBroker("), 1)
        self.assertEqual(re.findall(r"TRADE_ACTION_\w+", GUARD), ["TRADE_ACTION_DEAL"])
        self.assertIn("request.position=ticket;", GUARD)

    def test_the_run_is_recorded_before_the_reservation(self):
        evaluate = GOVERNOR[GOVERNOR.index("bool EvaluateUnderRun("):GOVERNOR.index("bool MarkSubmitted(")]
        self.assertLess(evaluate.index("m_run.Open("), evaluate.index('"RESERVE"'))
        self.assertLess(evaluate.index("if(!own_run)"), evaluate.index('"RESERVE"'))
        for name in ("bool ValidateReservedIntent(", "bool SubmissionStillAllowed("):
            self.assertIn("m_run.Mine(", body(GOVERNOR, name))


class ClosedByHandAndLateFills(unittest.TestCase):
    def test_the_decision_is_stored_before_the_release(self):
        commit = body(GOVERNOR, "bool ReleaseAfterOwnerReview(")
        order = ["GatherCloseEvidence(", "confirmed_hash!=e.hash", "RecordReview(", 'AppendEvent(ledger_handle,"RELEASE"']
        self.assertEqual(sorted(order, key=commit.index), order)
        self.assertIn("if(ok && stored && !e.released)", commit)
        self.assertNotIn("WriteOrKeep", body(CHARTS, "bool WriteReview("))

    def test_a_missing_position_is_no_proof(self):
        gather = body(GOVERNOR, "bool GatherCloseEvidence(")
        for needed in ("IsHaltDurable()", "HasMatchingPositionOrOrder(", "MeasureChart(", "STR1_REVIEW_SETTLE_SECONDS",
                       "REVIEW_ENTRY_OR_EXIT_DEAL_MISSING", "REVIEW_VOLUME_NOT_FULLY_CLOSED",
                       "REVIEW_ORDER_VOLUME_NOT_ACCOUNTED_FOR", "REVIEW_HISTORY_SHOWS_LESS_THAN_WAS_SEEN_BEFORE"):
            self.assertIn(needed, gather)

    def test_the_automatic_recovery_still_refuses_a_close_by_hand(self):
        self.assertNotIn("DEAL_REASON_CLIENT", body(GOVERNOR, "bool VerifyFlatHistory("))
        release = GOVERNOR[GOVERNOR.index("bool ReleaseAfterFlatHistory("):]
        self.assertLess(release.index("if(IsLate(position_id))"), release.index('AppendEvent(ledger_handle,"RELEASE"'))

    def test_only_the_confirmed_harness_action_reaches_the_release(self):
        callers = [p.name for p in MQL5.rglob("*.mq[5h]") if "CompleteOwnerClose(" in code(p.read_text(encoding="utf-8"))]
        self.assertEqual(sorted(callers), ["STR1_Lifecycle_FaultInjectionTests.mq5", "STR1_PendingStopLimitAdapter.mqh",
                                           "TickScalper_E1_StopLimit_DemoHarness.mq5"])
        self.assertEqual(HARNESS.count("CompleteOwnerClose("), 1)
        action = HARNESS[HARNESS.index("void ReconcileClosedPosition("):HARNESS.index("void ArmChartProtection(")]
        order = ["STR1_DEMO_RECONCILE_PHRASE", "InpReconcileReason", "ReviewOwnerClose(", "MessageBox(", "CompleteOwnerClose("]
        self.assertEqual(sorted(order, key=action.index), order)
        self.assertIn("MB_DEFBUTTON2", action)

    def test_neither_step_sends_or_clears(self):
        parts = [HARNESS[HARNESS.index("void ReconcileClosedPosition("):HARNESS.index("void ArmChartProtection(")]]
        parts += [body(GOVERNOR, "bool %s(" % n) for n in ("TrackExposure", "TrackClosedPositions", "GatherCloseEvidence",
                                                          "ReleaseAfterOwnerReview", "FinishedPositionStaysClosed")]
        for part in parts:
            for forbidden in ("STR1_SendToBroker", "OrderSend", "ClearMasterKillSwitch", "CommitOperatorClear", "FileDelete"):
                self.assertNotIn(forbidden, part)


if __name__ == "__main__":
    unittest.main()
