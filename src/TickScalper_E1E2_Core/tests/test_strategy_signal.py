"""Signal gate: the reference model, and that the MQL5 version is tested against it.

What the MQL5 gate does is executed by STR1_StrategySignal_FaultInjectionTests.mq5.
"""
import importlib.util
import re
import sys
import unittest
from dataclasses import replace
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]
MQL5 = ROOT / "MQL5"
EXEC = MQL5 / "Include" / "STR1" / "Execution"
NAME = "STR1_StrategySignal_FaultInjectionTests"
sys.path.insert(0, str(ROOT / "model"))
import strategy_signal as model  # noqa: E402


def code(text):
    return re.sub(r"//[^\n]*", "", re.sub(r'"(?:\\.|[^"\\])*"', '""', text))


GATE = (EXEC / "STR1_StrategySignal.mqh").read_text(encoding="utf-8")
SCRIPT = (MQL5 / "Scripts" / (NAME + ".mq5")).read_text(encoding="utf-8")
T0 = model.T0


class ReferenceModel(unittest.TestCase):
    def setUp(self):
        self.gate = model.SignalGate()
        self.assertTrue(self.gate.configure("TEST_STRATEGY", "1.0.0", "EURUSD", 1e-5, 5000, 30_000, 120_000))
        self.assertTrue(self.gate.start(T0))

    def accept(self, signal, now=None):
        return self.gate.accept(signal, 1.1, 1.1001, signal.signal_ms, now or T0 + 61_000)

    def test_same_cause_same_id_and_every_part_counts(self):
        base = ("TEST_STRATEGY", "1.0.0", "EURUSD", 0, T0)
        ids = {model.signal_id(*base)}
        self.assertEqual(ids, {model.signal_id(*base)})
        for i, other in enumerate(("OTHER", "1.0.1", "XAUUSD", 1, T0 + 1)):
            ids.add(model.signal_id(*base[:i], other, *base[i + 1:]))
        self.assertEqual(len(ids), 6)
        for one in ids:
            self.assertRegex(one, r"^SG[0-9A-F]{16}$")  # 8-24 safe characters

    def test_new_prices_do_not_make_a_new_signal(self):
        signal = model._signal()
        self.assertEqual(self.accept(signal), "")
        self.assertEqual(self.accept(replace(signal, trigger=1.1006, signal_ms=signal.signal_ms + 100)), "DUPLICATE_SIGNAL")

    def test_a_refused_signal_cannot_come_back_repaired(self):
        signal = model._signal()
        self.assertEqual(self.accept(replace(signal, trigger=1.100505)), "PRICE_NOT_ON_TICK_GRID")
        self.assertEqual(self.accept(signal), "DUPLICATE_SIGNAL")

    def test_nothing_from_before_the_start(self):
        self.assertEqual(self.accept(model._signal(cause=T0 - 1000), T0), "DATA_BEFORE_START_OR_WARMUP")

    def test_not_a_number(self):
        for field in ("trigger", "limit", "stop_loss", "take_profit"):
            for value in (float("nan"), float("inf")):
                self.assertEqual(model.geometry(0, **{**dict(trigger=1.2, limit=1.1, stop=1.0, target=1.3),
                                                      {"stop_loss": "stop", "take_profit": "target"}.get(field, field): value}),
                                 "STATIC_GEOMETRY_PRICE_MISSING_OR_INVALID")


class BothVersions(unittest.TestCase):
    def test_vector_file_is_the_models_output(self):
        self.assertEqual(model.VECTOR_FILE.read_text(encoding="utf-8"), model.vector_file_text())

    def test_vectors_reach_every_reason_of_the_mql5_gate(self):
        accept = GATE[GATE.index("string Verdict("):GATE.index("bool BuildIntent(")]
        reasons = set(re.findall(r'(?:return|reason=) ?"([A-Z_]+)"', accept)) - {"SIGNAL_MEMORY_FAILED"}
        geometry = (EXEC / "STR1_ExecutionContracts.mqh").read_text(encoding="utf-8")
        reasons |= set(re.findall(r'"(STATIC_GEOMETRY_\w+)"', geometry))
        answers = {line.rsplit("|", 1)[1] for line in model.vectors() if line.startswith("A|")}
        self.assertEqual(answers - {""}, reasons)
        self.assertEqual(len(reasons), 17)
        self.assertIn("", answers)

    def test_limits_are_the_same_numbers(self):
        self.assertIn("#define STR1_SIGNAL_CLOCK_RESOLUTION_MS %d " % model.CLOCK_RESOLUTION_MS, GATE)
        self.assertIn("#define STR1_SIGNAL_GRID_TOLERANCE %.5f " % model.GRID_TOLERANCE, GATE)
        contracts = (EXEC / "STR1_ExecutionContracts.mqh").read_text(encoding="utf-8")
        self.assertIn("#define STR1_MAX_PENDING_LIFETIME_SECONDS %d" % (model.MAX_LIFETIME_MS // 1000), contracts)


class Boundary(unittest.TestCase):
    def test_the_gate_reaches_no_broker_account_file_clock_or_risk_record(self):
        text = code(GATE)
        self.assertEqual(re.findall(r"#include (\S+)", GATE), ["<STR1/Execution/STR1_ExecutionContracts.mqh>"])
        self.assertIsNone(re.search(r"\b(Order|Position|History|Account|Symbol|Terminal|File|Global|Time|Web|Alert|Message)"
                                    r"\w*\(|CTrade|Governor|Journal|Policy", text))

    def test_a_strategy_cannot_name_volume_or_risk(self):
        fields = GATE[GATE.index("struct STR1_StrategySignal"):GATE.index("struct STR1_SignalOrderSettings")]
        self.assertIsNone(re.search(r"volume|risk|lots|confidence|magic", code(fields).lower()))

    def test_no_production_program_uses_it(self):
        users = {p.name for p in MQL5.rglob("*.mq[5h]") if "STR1_StrategySignal" in "".join(
            re.findall(r"^#include .*$", p.read_text(encoding="utf-8"), flags=re.M))}
        self.assertEqual(users, {NAME + ".mq5"})

    def test_ci_runs_every_case(self):
        path = REPO / "tools" / "ci" / "run_offline_fault_injection.py"
        spec = importlib.util.spec_from_file_location("runner_for_signal", path)
        runner = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(runner)
        self.assertEqual(set(re.findall(r'g_case="(G\d+_\w+)";', SCRIPT)), set(runner.SUITES[NAME]))
        self.assertEqual(sum(runner.SUITES[NAME].values()), 29)
        self.assertEqual(re.findall(r"^#include (.+)$", SCRIPT, flags=re.M)[0], "<STR1/Execution/STR1_FakeBroker.mqh>")
        self.assertLess(SCRIPT.index("#define STR1_FAULT_INJECTION"), SCRIPT.index("#include"))
        for real in ("#undef", "#import", "CTrade", "OrderSend", "STR1_MARKET_ENTRY_ENABLED"):
            self.assertNotIn(real, code(SCRIPT))
        workflow = (REPO / ".github/workflows/tickscalper-e1-stop-limit-lifecycle.yml").read_text(encoding="utf-8")
        for needed in ("--suite " + NAME, f'@("{NAME}","signal-gate")', '"STR1_StrategySignal.mqh"',
                       '"STR1_StrategySignalVectors.mqh"', "Native signal-gate execution failed"):
            self.assertIn(needed, workflow)


if __name__ == "__main__":
    unittest.main()
