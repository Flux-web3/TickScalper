"""Strategy registry plumbing (decisions D10/D11): magic derivation, conflict
guard, module stop/target anchoring and lifecycle wiring."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
EXPERT = (ROOT / "MQL5/Experts/DualStrategyDemoEA.mq5").read_text()


def section(start, end):
    i = EXPERT.index(start)
    return EXPERT[i:EXPERT.index(end, i)]


BASE = 860000000000


def str_magics(suffix):
    return BASE + suffix + 1, BASE + suffix + 2


def registry_magic(suffix, k):
    return BASE + suffix + 1 + (k << 54)


class RegistryMagicTests(unittest.TestCase):
    def test_registry_magics_never_collide_across_instances(self):
        # magic_suffix = (hash & 0x000FFFFFFFFFFFFF) * 2 -> even, < 2**53.
        suffixes = [0, 2, 4, 2 * 0x000FFFFFFFFFFFFF, 2 * 0x000FFFFFFFFFFFFE, 123456 * 2]
        seen = {}
        for s in suffixes:
            for m in (*str_magics(s), *(registry_magic(s, k) for k in range(1, 9))):
                self.assertNotIn(m, seen, (s, m, seen.get(m)))
                seen[m] = s
                self.assertLess(m, 2 ** 63)  # MT5 exposes magic through signed long

    def test_source_matches_reference_derivation(self):
        self.assertIn("return(860000000000+magic_suffix+1+((ulong)k<<54));", EXPERT)
        self.assertIn("g_slots[k].magic=RegistryMagic(magic_suffix,k+1);", EXPERT)


class RegistryWiringTests(unittest.TestCase):
    def test_every_lifecycle_path_iterates_the_slots(self):
        self.assertIn("CheckPendingTradeConfirmation(g_slots[k].pending);", EXPERT)
        self.assertIn("ManageStrategyPosition(g_slots[k].id,g_slots[k].magic", EXPERT)
        self.assertIn("TryUpdateTrailingStop(g_slots[k].id,g_slots[k].magic", EXPERT)
        self.assertIn("EvaluateRegistryModule(k,g_latest_tick", EXPERT)
        on_tick = section("void OnTick", "void OnTimer")
        self.assertIn("if(g_slots[k].enabled)", on_tick)  # switch gates NEW entries only

    def test_all_registered_magics_are_bound_to_the_policy_and_governor(self):
        policy = section("void BuildRiskPolicy", "bool CollectFreshTickBatch")
        self.assertIn("g_policy.extra_strategy_count=ArraySize(g_slots);", policy)
        self.assertNotIn(".enabled", policy)  # disabled modules' positions stay counted
        self.assertIn("registry_magics[k]=g_slots[k].magic;", EXPERT)

    def test_position_count_includes_registry_magics(self):
        count = section("int CountTickScalperPositions", "double g_status_daily_net")
        self.assertIn("IsChartStrategyMagic(magic)", count)


class ConflictGuardTests(unittest.TestCase):
    def test_opposite_position_of_another_chart_strategy_blocks_entry(self):
        guard = section("bool OppositeChartPositionExists", "bool BuildModuleStopAndTarget")
        self.assertIn("return(true); // fail closed", guard)
        self.assertIn("magic==own_magic || !IsChartStrategyMagic(magic)", guard)
        entry = section("void TryOpenStrategyTrade", "void CheckPendingTradeConfirmation")
        self.assertLess(entry.index("OppositeChartPositionExists(magic,signal.direction"),
                        entry.index("g_governor.EvaluateAndReserve"))


def module_levels(direction, bid, ask, sl, tp, tick, min_dist):
    """Python reference of BuildModuleStopAndTarget (prices in tick units)."""
    import math
    if direction > 0:
        stop = math.floor(min(ask - sl * tick, bid - min_dist) / tick + 1e-9) * tick
        target = math.ceil(max(ask + tp * tick, bid + min_dist) / tick - 1e-9) * tick if tp > 0 else 0.0
        return stop, target
    stop = math.ceil(max(bid + sl * tick, ask + min_dist) / tick - 1e-9) * tick
    target = math.floor(min(bid - tp * tick, ask - min_dist) / tick + 1e-9) * tick if tp > 0 else 0.0
    return stop, target


class ModuleStopTests(unittest.TestCase):
    def test_levels_are_measured_from_the_entry_side_like_the_simulator(self):
        # EURUSD-like: tick 0.00001, spread 3 ticks, sl 10, tp 5, no broker minimum issue.
        stop, target = module_levels(1, 1.10000, 1.10003, 10, 5, 0.00001, 0.00002)
        self.assertAlmostEqual(stop, 1.09993, places=8)   # ask - 10 ticks
        self.assertAlmostEqual(target, 1.10008, places=8)  # ask + 5 ticks
        stop, target = module_levels(-1, 1.10000, 1.10003, 10, 5, 0.00001, 0.00002)
        self.assertAlmostEqual(stop, 1.10010, places=8)   # bid + 10 ticks
        self.assertAlmostEqual(target, 1.09995, places=8)  # bid - 5 ticks

    def test_broker_minimum_distance_widens_never_tightens(self):
        stop, target = module_levels(1, 1.10000, 1.10003, 1, 1, 0.00001, 0.00010)
        self.assertLessEqual(stop, 1.10000 - 0.00010 + 1e-12)
        self.assertGreaterEqual(target, 1.10000 + 0.00010 - 1e-12)

    def test_source_matches_reference(self):
        body = section("bool BuildModuleStopAndTarget", "void UpdateTrailingStopsForModules")
        self.assertIn("MathMin(tick.ask-sl_ticks*tick_size,tick.bid-minimum_distance)", body)
        self.assertIn("MathMax(tick.ask+tp_ticks*tick_size,tick.bid+minimum_distance)", body)
        self.assertIn("MathMax(tick.bid+sl_ticks*tick_size,tick.ask+minimum_distance)", body)
        self.assertIn("MathMin(tick.bid-tp_ticks*tick_size,tick.ask-minimum_distance)", body)


if __name__ == "__main__":
    unittest.main()
