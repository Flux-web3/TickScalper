"""Behavioural tests for risk-based lot sizing (decision D8).

`size_volume_to_risk` below is a line-for-line Python reference of the MQL5
STR1_AccountRiskGovernor::SizeVolumeToRisk. test_mql5_formula_matches_reference
pins the MQL5 source to the same arithmetic, so the numeric cases here describe
what the EA does.
"""
import math
import re
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
GOVERNOR = (REPO / "src" / "STR1_EXECUTION_CORE_E1_E2_v0.1.0" / "MQL5" / "Include" / "STR1" /
            "Execution" / "STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")


def size_volume_to_risk(available_risk, max_trade_risk, risk_per_lot, cost_per_lot, margin_per_lot,
                        available_margin, free_margin, max_order_lots, requested_lots,
                        vmin, vmax, vstep):
    """Returns (volume, reason). volume None = entry denied."""
    if risk_per_lot <= 0 or margin_per_lot <= 0:
        return None, "CALC_FAILED"
    free_margin = max(free_margin, 0.0)
    budget = min(available_risk, max_trade_risk)
    lots_by_risk = budget / (risk_per_lot + cost_per_lot)
    lots_by_margin = min(available_margin, free_margin) / margin_per_lot
    cap = min(lots_by_risk, lots_by_margin, max_order_lots, requested_lots, vmax)
    if cap < vmin - 1e-8:
        return None, "SIZED_VOLUME_BELOW_BROKER_MINIMUM"
    steps = math.floor((cap - vmin) / vstep + 1e-7)
    volume = round(vmin + steps * vstep, 8)
    if volume > cap + 1e-8:
        volume = round(volume - vstep, 8)
    if volume < vmin - 1e-8:
        return None, "SIZED_VOLUME_BELOW_BROKER_MINIMUM_AFTER_STEP_ROUNDING"
    return volume, "OK"


# Worked example used in the docs: 10,000 USD chart equity, 2 % risk = 200 USD.
EUR = dict(risk_per_lot=10.0, cost_per_lot=6.0)      # 10-tick (1 pip) stop, Tickmill Raw 6 USD/lot round turn
XAU = dict(risk_per_lot=100.0, cost_per_lot=6.0)     # 100-tick (1.00 USD) stop on 100 oz


def size(**kw):
    base = dict(available_risk=200.0, max_trade_risk=200.0, available_margin=3000.0, free_margin=10_000.0,
                max_order_lots=500.0, requested_lots=500.0, vmin=0.01, vmax=500.0, vstep=0.01,
                margin_per_lot=216.0)
    base.update(kw)
    return size_volume_to_risk(**base)


class RiskSizingTests(unittest.TestCase):
    def test_eurusd_two_percent_example(self):
        v, _ = size(**EUR)                      # 200 / 16 = 12.5 lots; margin 12.5*216 = 2700 <= 3000
        self.assertAlmostEqual(v, 12.5)

    def test_xauusd_two_percent_example_floors_to_step(self):
        v, _ = size(**XAU, margin_per_lot=520.0)  # 200 / 106 = 1.8867 -> 1.88 (never 1.89)
        self.assertAlmostEqual(v, 1.88)
        self.assertLessEqual(v * 106.0, 200.0)

    def test_never_exceeds_risk_budget_across_many_cases(self):
        for budget in (1.0, 7.3, 50.0, 199.99, 200.0, 1234.5):
            for rpl in (0.37, 1.0, 9.99, 10.0, 16.0, 106.0):
                v, why = size(available_risk=budget, max_trade_risk=budget, risk_per_lot=rpl, cost_per_lot=0.0,
                              margin_per_lot=1.0, available_margin=1e9, free_margin=1e9,
                              max_order_lots=1e6, requested_lots=1e6, vmax=1e6)   # only risk binds
                if v is None:
                    self.assertLess(budget / rpl, 0.01)
                    continue
                self.assertLessEqual(v * rpl, budget + 1e-9)
                self.assertGreater((v + 0.01) * rpl, budget - 1e-9)   # nearest step not above the budget

    def test_margin_budget_binds_before_risk(self):
        v, _ = size(**EUR, margin_per_lot=3600.0)   # 1:30 leverage: 3000 / 3600 = 0.833 -> 0.83
        self.assertAlmostEqual(v, 0.83)

    def test_broker_free_margin_binds(self):
        v, _ = size(**EUR, free_margin=500.0)       # 500 / 216 = 2.31
        self.assertAlmostEqual(v, 2.31)

    def test_owner_cap_binds(self):
        v, _ = size(**EUR, max_order_lots=5.0, requested_lots=5.0)
        self.assertAlmostEqual(v, 5.0)

    def test_budget_below_broker_minimum_denies_instead_of_rounding_up(self):
        v, why = size(available_risk=0.10, max_trade_risk=0.10, **EUR)   # 0.10/16 = 0.006 < 0.01
        self.assertIsNone(v)
        self.assertEqual(why, "SIZED_VOLUME_BELOW_BROKER_MINIMUM")

    def test_second_position_uses_remaining_open_risk(self):
        # per-trade 200, total ceiling 400, 350 already open -> only 50 left
        v, _ = size(available_risk=50.0, **EUR)
        self.assertAlmostEqual(v, 3.12)

    def test_mql5_formula_matches_reference(self):
        body = GOVERNOR.split("bool SizeVolumeToRisk", 1)[1].split("bool CalculateStopRisk", 1)[0]
        for line in (
            "double budget=MathMin(available_risk,policy.max_trade_risk_currency);",
            "double lots_by_risk=budget/(risk_per_lot+cost_per_lot);",
            "double lots_by_margin=MathMin(available_margin,free_margin)/margin_per_lot;",
            "double cap=MathMin(lots_by_risk,lots_by_margin);",
            "cap=MathMin(cap,MathMin(policy.max_order_volume_lots,intent.requested_volume));",
            "cap=MathMin(cap,volume_max);",
            "if(!MathIsValidNumber(cap) || cap<volume_min-0.00000001)",
            "double steps=MathFloor((cap-volume_min)/volume_step+0.0000001);",
            "volume=NormalizeDouble(volume_min+steps*volume_step,8);",
            "if(volume>cap+0.00000001)",
            "volume=NormalizeDouble(volume-volume_step,8);",
        ):
            self.assertIn(line, body)
        self.assertIsNotNone(re.search(r"CalculateStopRisk\(order_type,intent\.symbol,1\.0,entry,", body))
        self.assertIn("OrderCalcMargin(order_type,intent.symbol,1.0,entry,margin_per_lot)", body)


if __name__ == "__main__":
    unittest.main()


EA = (REPO / "src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Experts/DualStrategyDemoEA.mq5").read_text(encoding="utf-8")


class EditableRiskInputTests(unittest.TestCase):
    """Per-trade risk defaults to 2% but is an owner input, not a code-level ceiling."""

    def test_owner_risk_percentages_are_independent_and_editable(self):
        self.assertIn("input double InpRiskPerTradePercent=2.0;", EA)
        self.assertIn("input double InpDailyLossLimitPercent=10.0;", EA)
        self.assertIn("input double InpMaxOverallLossPercent=20.0;", EA)
        self.assertIn("input double InpMaxMarginPercent=30.0;", EA)
        self.assertNotIn("CfgMaxRiskPerTradePercent", EA)
        self.assertNotIn("InpRiskPerTradePercent>InpMaxOverallLossPercent", EA)
        self.assertNotIn("InpRiskPerTradePercent>InpDailyLossLimitPercent", EA)
        self.assertNotIn("InpMaxOverallLossPercent>20.0", EA)
        self.assertNotIn("InpDailyLossLimitPercent>10.0", EA)
        self.assertNotIn("InpMaxMarginPercent>30.0", EA)
        self.assertIn("g_policy.max_trade_risk_currency=equity*InpRiskPerTradePercent/100.0;", EA)
        self.assertIn("g_policy.max_overall_loss_currency=equity*InpMaxOverallLossPercent/100.0;", EA)

    def test_governor_has_no_hardcoded_two_percent_trade_cap(self):
        core = REPO / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution"
        contracts = (core / "STR1_ExecutionContracts.mqh").read_text(encoding="utf-8")
        gov = (core / "STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
        validate = gov.split("bool ValidatePolicy", 1)[1].split("bool AccountMatchesPolicy", 1)[0]
        self.assertNotIn("STR1_MAX_TRADE_RISK_FRACTION", contracts)
        self.assertNotIn("policy.max_trade_risk_currency>policy.reference_equity", validate)
        self.assertIn("policy.max_trade_risk_currency<=0.0", validate)
        self.assertIn("policy.max_overall_loss_currency", validate)

    def test_overall_loss_stop_is_per_chart_and_persists_halt(self):
        core = REPO / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution"
        gov = (core / "STR1_AccountRiskGovernor.mqh").read_text(encoding="utf-8")
        self.assertIn("LoadOrCreateInstanceLossBaseline", gov)
        self.assertIn("GetInstanceNetPnlSince", gov)
        self.assertIn("CheckOverallLossStop", gov)
        self.assertIn("OVERALL_LOSS_LIMIT_REACHED", gov)
        self.assertIn("g_overall_loss_limit_triggered=true;", EA)
        self.assertIn("g_str01_reversal_exit_latched=true;", EA)
        self.assertIn("ManageAllStrategyPositions();", EA)

    def test_strategy_count_does_not_multiply_the_budget(self):
        ea = EA
        policy = ea.split("void BuildRiskPolicy", 1)[1].split("bool CollectFreshTickBatch", 1)[0]
        self.assertIn("g_policy.max_total_open_risk_currency=per_trade*CfgTotalRiskMultiple;", policy)
        self.assertIn("g_policy.max_strategy_open_risk_currency=per_trade*CfgPerStrategyRiskMultiple;", policy)
        self.assertIn("g_policy.max_open_positions=CfgMaxOpenPositions;", policy)
        self.assertNotIn("ArraySize(g_slots)*", policy)
        for rpl in (1.0, 10.0, 106.0):
            v, _ = size_volume_to_risk(1e9, 200.0, rpl, 6.0, 1.0, 1e9, 1e9, 1e6, 1e6, 0.01, 1e6, 0.01)
            self.assertLessEqual(v * (rpl + 6.0), 200.0 + 1e-6)
