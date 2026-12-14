"""Source-policy tests for the registry modules (D13) and session gating (A4.9)."""
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]
EA = (ROOT / "MQL5/Experts/DualStrategyDemoEA.mq5").read_text()
MOD = ROOT / "MQL5/Include/TickScalperModules"


def section(text, start, end):
    a = text.index(start)
    return text[a:text.index(end, a + len(start))]


class ModuleRegistryTests(unittest.TestCase):
    def test_modules_are_included_and_registered_in_fixed_order(self):
        for f in ("TSM_Str03.mqh", "TSM_Str04.mqh", "TSM_Str05.mqh", "TSM_Str16.mqh", "TSM_SessionClock.mqh"):
            self.assertIn(f"#include <TickScalperModules/{f}>", EA)
            self.assertTrue((MOD / f).exists(), f)
        reg = section(EA, "bool RegisterStrategySlots", "bool TsmAddQuote")
        ids = re.findall(r'ConfigureSlot\((\d),"(STR\d\d)"', reg)
        self.assertEqual(sorted(set(ids)), [("0", "STR03"), ("1", "STR04"), ("2", "STR05"), ("3", "STR16")])
        self.assertIn("ArrayResize(g_slots,4);", reg)
        self.assertIn("g_slots[k].magic=RegistryMagic(magic_suffix,k+1);", reg)

    def test_every_strategy_is_off_by_default(self):
        for name in ("InpUseSTR1", "InpUseSTR2", "InpUseSTR03", "InpUseSTR04", "InpUseSTR05", "InpUseSTR16"):
            self.assertRegex(EA, rf"input bool\s+{name}=false;")
        self.assertRegex(EA, r"input bool\s+InpAllowNewTrades=false;")

    def test_modules_see_every_quote_in_order_even_when_disabled(self):
        batch = section(EA, "bool ProcessFreshTickBatch", "void EvaluateSTR01")
        add = batch.index("TsmAddQuote(g_latest_tick)")
        loop = batch.index("EvaluateRegistryModule(k,g_latest_tick")
        self.assertLess(add, loop)
        self.assertNotIn("g_slots[k].enabled", batch)          # evaluation never depends on enable

    def test_module_history_resets_each_broker_day(self):
        add = section(EA, "bool TsmAddQuote", "void EvaluateRegistryModule")
        self.assertIn("tick.time_msc/86400000", add)
        for call in ("g_tsm_history.Reset", "g_tsm_str03.ResetState", "g_tsm_str04.ResetState",
                     "g_tsm_str05.ResetState"):
            self.assertIn(call, add)

    def test_module_signals_carry_sl_and_reject_invalid_distances(self):
        ev = section(EA, "void EvaluateRegistryModule", "// Registry magic")
        self.assertIn("s.sl_ticks<=0.0", ev)
        self.assertIn("signal.sl_ticks=s.sl_ticks;", ev)
        self.assertIn("signal.source_quote_sequence=quote_sequence;", ev)

    def test_module_hold_never_exceeds_owner_max_hold(self):
        cfg = section(EA, "void ConfigureSlot", "bool RegisterStrategySlots")
        self.assertIn("MathMin(hold_seconds,InpMaxHoldSeconds)", cfg)

    def test_slot_maintenance_and_cooldown_restore_cover_modules(self):
        init = section(EA, "int OnInit(void)", "void OnDeinit(const int reason)")
        self.assertIn("ReconcileUnconfirmedSubmission(\n                            _Symbol,g_slots[k].magic", init)
        self.assertIn("GetLastStrategyIntentTime(_Symbol,g_slots[k].id,g_slots[k].magic", init)

    def test_module_sources_stay_in_the_cpp_compatible_subset(self):
        # The equivalence test compiles these as C++; guard the most likely slips.
        for f in MOD.glob("*.mqh"):
            text = re.sub(r"//.*", "", f.read_text())
            for banned in ("ArrayResize", "string ", "datetime", "Print", "[];", "GetPointer"):
                self.assertNotIn(banned, text, f"{f.name}: {banned}")


class SessionGatingTests(unittest.TestCase):
    def test_gate_is_in_entry_path_only(self):
        entry = section(EA, "void TryOpenStrategyTrade", "bool OpenStrategyTrade") \
            if "bool OpenStrategyTrade" in EA else section(EA, "void TryOpenStrategyTrade", "void CheckPendingTradeConfirmation")
        self.assertIn("SessionAllowsEntry(strategy_id,session_reason)", entry)
        protective = [section(EA, "void TryUpdateTrailingStop", "void ManageStrategyPosition"),
                      section(EA, "void ManageStrategyPosition", "void ManageAllStrategyPositions")]
        for body in protective:
            self.assertNotIn("SessionAllowsEntry", body)
            self.assertNotIn("TSM_ActiveSessions", body)

    def test_gate_order_after_signal_before_reservation(self):
        entry = section(EA, "void TryOpenStrategyTrade", "EvaluateAndReserve")
        self.assertLess(entry.index("if(!signal.active"), entry.index("SessionAllowsEntry"))

    def test_clock_fails_safe(self):
        clock = section(EA, "void UpdateBrokerClock", "bool SessionAllowsEntry")
        self.assertIn("MathRound((double)raw/1800.0)*1800", clock)
        self.assertIn(">120.0", clock)
        self.assertIn("g_broker_offset_valid=false;", clock)
        gate = section(EA, "bool SessionAllowsEntry", "void TryOpenStrategyTrade")
        self.assertIn("if(!g_broker_offset_valid)", gate)
        self.assertIn("CfgBrokerOffsetSettleSeconds", gate)
        self.assertIn("g_latest_tick.time_msc-g_broker_offset_seconds*1000", gate)
        self.assertIn("UpdateBrokerClock();", section(EA, "void OnTimer(void)", "UpdateStatusPanel();\n  }"))

    def test_each_strategy_has_its_own_session_preset(self):
        pf = section(EA, "ENUM_TS_SESSION_PRESET SessionPresetFor", "string SessionMaskText")
        for sid, inp in (("STR1", "InpSessionsSTR1"), ("STR2", "InpSessionsSTR2"), ("STR03", "InpSessionsSTR03"),
                         ("STR04", "InpSessionsSTR04"), ("STR05", "InpSessionsSTR05"),
                         ("STR16", "InpSessionsSTR16")):
            self.assertIn(f'if(strategy_id=="{sid}") return({inp});', pf)

    def test_weekday_and_news_options(self):
        gate = section(EA, "bool SessionAllowsEntry", "void TryOpenStrategyTrade")
        self.assertIn("InpTuesdayToThursdayOnly && (weekday<1 || weekday>3)", gate)
        self.assertIn("TSM_InUsReleaseBlackout(utc_ms) || InFomcBlackout(utc_ms)", gate)

    def test_compile_staging_includes_modules(self):
        script = (REPO / "tools/native_compile_wine.sh").read_text()
        self.assertIn("TickScalperModules/*.mqh", script)
        wf = (REPO / ".github/workflows/compile-mt5-native.yml").read_text()
        self.assertIn('Copy-Item "$dualModulesRoot\\*.mqh" $dualModulesTarget', wf)


if __name__ == "__main__":
    unittest.main()
