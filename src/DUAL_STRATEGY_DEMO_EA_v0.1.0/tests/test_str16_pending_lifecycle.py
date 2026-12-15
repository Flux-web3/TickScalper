"""Source-policy tests for the STR-16 pending stop-order lifecycle (D14).

These pin the safety properties of the MQL5 source; they do not execute MT5.
Behaviour on a live Tickmill demo server remains unverified until a DEMO run.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
REPO = ROOT.parents[1]
EA = (ROOT / "MQL5/Experts/DualStrategyDemoEA.mq5").read_text()
CORE = REPO / "src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/MQL5/Include/STR1/Execution"
GOV = (CORE / "STR1_AccountRiskGovernor.mqh").read_text()
ADP = (CORE / "STR1_ExecutionAdapter.mqh").read_text()


def section(text, start, end):
    a = text.index(start)
    return text[a:text.index(end, a + len(start))]


class GovernorPendingTests(unittest.TestCase):
    def test_resting_order_is_admitted_only_when_covered_by_its_reservation(self):
        mae = section(GOV, "bool MeasureAccountExposure", "bool CalculateDailyNetPnl")
        self.assertIn("SelectedOrderIsCoveredRestingStop(rows,policy,cover_reason)", mae)
        self.assertIn("INSTANCE_PENDING_ORDER_PRESENT_REQUIRES_RECONCILIATION", mae)
        cov = section(GOV, "bool SelectedOrderIsCoveredRestingStop", "bool MeasureAccountExposure")
        for needle in ("MULTIPLE_RESERVATIONS_FOR_RESTING_ORDER", "RESTING_ORDER_HAS_NO_RESERVATION",
                       "STR1_RESERVATION_SUBMITTED", "position_identifier!=0",
                       "RESTING_ORDER_POLICY_CHANGED", "RESTING_ORDER_WITH_LIVE_POSITION_PARTIAL_FILL",
                       "PendingStopRiskFits("):
            self.assertIn(needle, cov)

    def test_resting_order_risk_is_checked_at_order_price_with_costs(self):
        fits = section(GOV, "bool PendingStopRiskFits", "bool HasLivePositionFor")
        self.assertIn("ORDER_TYPE_BUY_STOP && type!=ORDER_TYPE_SELL_STOP", fits)   # stops only
        self.assertIn("volume>row.approved_volume", fits)
        self.assertIn("CalculateStopRisk(side,row.symbol,volume,price,stop", fits)
        self.assertIn("risk+costs>row.risk_currency+0.01", fits)
        self.assertIn("risk+costs>policy.max_trade_risk_currency+0.01", fits)   # D12 2% cap

    def test_unmatched_active_reservation_counts_as_exposure_and_a_position(self):
        mae = section(GOV, "bool MeasureAccountExposure", "bool CalculateDailyNetPnl")
        tail = mae[mae.index("for(int r=0;r<ArraySize(rows);r++)"):]
        for needle in ("total_risk+=rows[r].risk_currency", "margin_used+=rows[r].margin_currency",
                       "open_position_count++"):
            self.assertIn(needle, tail)

    def test_pending_admission_sizes_at_order_price_and_validates_geometry(self):
        self.assertIn("double entry=(m_pending_entry>0.0 ? m_pending_entry :", GOV)
        self.assertIn("PENDING_STOP_LEVEL_OR_STOP_INVALID", GOV)
        w = section(GOV, "bool EvaluateAndReservePendingStop", "bool CheckPendingStopRisk")
        self.assertIn("m_pending_entry=order_price;", w)
        self.assertIn("m_pending_entry=0.0;", w)                  # always reset

    def test_no_fill_release_requires_broker_history_proof(self):
        rel = section(GOV, "bool ReleasePendingNoFill", "bool ValidateFilledPendingPosition")
        for needle in ("PENDING_ORDER_STILL_LIVE", "HasMatchingPositionOrOrder", "HistoryOrderSelect",
                       "ORDER_STATE_CANCELED", "ORDER_STATE_EXPIRED", "ORDER_STATE_REJECTED",
                       "initial_volume-current_volume", "DEAL_ORDER", "PENDING_ORDER_HAS_DEAL_EVIDENCE",
                       '"NO_FILL_RELEASE"'):
            self.assertIn(needle, rel)

    def test_post_fill_uses_ordinary_checks_with_final_order_reference(self):
        w = section(GOV, "bool ValidateFilledPendingPosition", "bool ValidateReservedIntent")
        self.assertIn("ValidateFilledPositionRisk(intent,policy,decision,position_id,reason)", w)
        self.assertIn("m_pending_fill_reference=0.0;", w)
        self.assertIn("m_pending_fill_reference>0.0 ? m_pending_fill_reference", GOV)
        self.assertIn("m_pending_fill_stop>0.0 ? m_pending_fill_stop", GOV)


class AdapterPendingTests(unittest.TestCase):
    def test_single_placement_with_reservation_lifecycle(self):
        sub = section(ADP, "bool SubmitPendingStopOnce", "bool ModifyPendingStopOnce")
        order = [sub.index(x) for x in ("ValidateReservedIntent", "CheckPendingStopRisk", "OrderCheck(request,check)",
                                        "governor.MarkSubmitted", "OrderSend(request,result)")]
        self.assertEqual(order, sorted(order))
        self.assertEqual(sub.count("OrderSend("), 1)
        self.assertIn("TRADE_ACTION_PENDING", sub)
        self.assertIn("request.sl=intent.stop_loss_price;", sub)   # protected from the start
        self.assertIn("ReleaseDefinitiveRejection", sub)
        self.assertIn("governor.MarkUnknown", sub)                 # unknown outcome keeps reservation
        self.assertIn("ORDER_TIME_SPECIFIED", sub)                 # server-side backstop expiry

    def test_modify_rechecks_risk_and_respects_freeze_level(self):
        mod = section(ADP, "bool ModifyPendingStopOnce", "bool CancelPendingOnce")
        self.assertIn("SYMBOL_TRADE_FREEZE_LEVEL", mod)
        self.assertLess(mod.index("CheckPendingStopRisk"), mod.index("OrderSend(request,result)"))
        self.assertIn("TRADE_ACTION_MODIFY", mod)


class EaPendingLifecycleTests(unittest.TestCase):
    MAN = section(EA, "void ManageStr16Order", "void ReconcileStr16Orphans")

    def test_placement_goes_through_pending_admission(self):
        place = section(EA, "void PlaceStr16Order", "void RequestStr16Cancel")
        self.assertIn("g_governor.EvaluateAndReservePendingStop(intent,g_policy,order_price,decision,reason)", place)
        self.assertIn("g_adapter.SubmitPendingStopOnce(", place)
        self.assertIn("ValidateRestingPendingOrder", place)
        entry = section(EA, "void TryOpenStrategyTrade", "void CheckPendingTradeConfirmation")
        self.assertNotIn("SessionAllowsEntry", entry)
        self.assertLess(entry.index("TradingPermissionsReady"), entry.index("PlaceStr16Order("))
        self.assertLess(entry.index("OppositeChartPositionExists(magic"), entry.index("PlaceStr16Order("))
        self.assertLess(entry.index("OppositeChartPositionExists(magic"), entry.index("PlaceStr16Order("))
        self.assertIn('if(strategy_id=="STR16" && g_str16.active)', entry)

    def test_cancel_conditions(self):
        why = section(EA, "bool Str16CancelReason", "void TrailStr16Order")
        for needle in ("g_slots[k].enabled", "InpAllowNewTrades", "IsHaltActive", "maintenance active",
                       "TradingPermissionsReady", "broker day changed", "CfgSTR16OrderExpiryMs",
                       "ModuleSpreadCapTicks()", "OppositeChartPositionExists",
                       "max_daily_loss_currency"):
            self.assertIn(needle, why)
        self.assertNotIn("SessionAllowsEntry", why)
        self.assertNotIn("session closed", why)

    def test_trailing_moves_only_toward_market_and_rechecks(self):
        tr = section(EA, "void TrailStr16Order", "ulong Str16PositionIdFromHistory")
        self.assertIn("desired>=g_str16.price-half", tr)
        self.assertIn("desired<=g_str16.price+half", tr)
        self.assertIn("ModifyPendingStopOnce", tr)
        self.assertIn("ValidateRestingPendingOrder", tr)
        self.assertIn("STR16_MODIFIED_ORDER_NOT_COVERED", tr)

    def test_fill_partial_and_no_fill_paths(self):
        m = self.MAN
        self.assertIn("STR16_PARTIAL_FILL_REQUIRES_RECONCILIATION", m)
        self.assertLess(m.index("if(live && has_pos)"), m.index("if(live)\n"))
        self.assertIn("ConfirmPositionVisible(g_str16.intent,g_str16.policy,g_str16.decision", m)
        self.assertIn("ReleasePendingNoFill(g_str16.intent_id,g_str16.ticket", m)
        self.assertIn("ReleaseAfterFlatHistory", m)               # filled and closed before observed
        self.assertIn("STR16_ORDER_OUTCOME_UNPROVEN", m)           # fail closed
        self.assertIn("CfgSTR16OutcomeProofTimeoutMs", m)

    def test_restart_reconciliation_and_ea_stop(self):
        orphan = section(EA, "void ReconcileStr16Orphans", "void CheckPendingTradeConfirmation")
        self.assertIn("RequestStr16Cancel(\"recovered order", orphan)
        self.assertIn("STR16_UNEXPECTED_SECOND_ORDER", orphan)
        self.assertIn("ReleasePendingNoFill(row.intent_id,found", orphan)
        self.assertIn("count!=1", orphan)                           # ambiguous history: no release
        init = section(EA, "int OnInit", "void OnDeinit")
        self.assertIn("ReconcileStr16Orphans();", init)
        deinit = section(EA, "void OnDeinit", "void OnTick")
        self.assertIn("CancelPendingOnce(g_str16.ticket", deinit)

    def test_resting_reservation_is_not_mistaken_for_an_orphan_submission(self):
        mgr = section(EA, "void ManageStrategyPosition", "void ManageAllStrategyPositions")
        self.assertIn('strategy_id=="STR16" && g_str16.active && g_str16.intent_id==reservation.intent_id', mgr)

    def test_resting_order_blocks_opposite_entries(self):
        opp = section(EA, "bool OppositeChartPositionExists", "bool BuildModuleStopAndTarget")
        self.assertIn("STR16 resting stop order", opp)

    def test_manager_runs_on_ticks_and_connected_timer(self):
        # Timer maintenance is intentionally guarded by terminal connectivity;
        # loss-limit monitoring and trailing protection remain separate.
        self.assertIn("ManageStr16Order();", EA.split("void OnTimer", 1)[1])
        self.assertIn("ManageStr16Order();", section(EA, "void OnTick", "void OnTimer"))
        timer = EA.split("void OnTimer", 1)[1]
        self.assertLess(timer.index("if(TerminalInfoInteger(TERMINAL_CONNECTED))"),
                        timer.index("ManageStr16Order();"))


if __name__ == "__main__":
    unittest.main()
