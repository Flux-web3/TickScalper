import unittest

from execution_lifecycle import Event, ExecutionLifecycle, State


def ev(event_id, kind, **data):
    return Event(event_id=event_id, kind=kind, data=data)


class ExecutionLifecycleTests(unittest.TestCase):
    def fresh(self, volume=0.01):
        return ExecutionLifecycle(requested_volume=volume)

    def record_intent(self, flow, volume=0.01, risk=10.0, balance=1000.0):
        flow.apply(ev("intent", "intent_recorded", volume=volume,
                      reference_price=1.10000, balance=balance,
                      estimated_risk=risk))

    def ack(self, flow, ticket=7001, retcode=10009):
        flow.apply(ev("send", "send_result", call_ok=True,
                      retcode=retcode, order_ticket=ticket))

    def deal(self, flow, ticket=9001, order=7001, volume=0.01,
             entry="IN", position=8001):
        flow.apply(ev(f"deal-{ticket}", "deal_add", deal_ticket=ticket,
                      order_ticket=order, volume=volume, entry=entry,
                      position_id=position))

    def test_send_ack_is_not_a_fill(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.assertEqual(f.state, State.AWAITING_DEAL)
        self.assertEqual(f.filled_volume, 0.0)

    def test_done_retcode_is_not_a_fill(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f, retcode=10009)
        self.assertNotEqual(f.state, State.OPEN_PROTECTED)
        self.assertEqual(f.filled_volume, 0.0)

    def test_placed_retcode_is_not_a_fill(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f, retcode=10008)
        self.assertEqual(f.state, State.AWAITING_DEAL)
        self.assertEqual(f.filled_volume, 0.0)

    def test_matching_broker_deal_confirms_fill(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        self.assertEqual(f.state, State.FILLED_UNPROTECTED)
        self.assertAlmostEqual(f.filled_volume, 0.01)

    def test_deal_before_send_response_is_reconciled(self):
        f = self.fresh()
        self.record_intent(f)
        self.deal(f)
        self.assertEqual(f.state, State.AWAITING_DEAL)
        self.ack(f)
        self.assertEqual(f.state, State.FILLED_UNPROTECTED)
        self.assertAlmostEqual(f.filled_volume, 0.01)

    def test_duplicate_deal_ticket_does_not_double_count(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f, ticket=9001)
        f.apply(ev("deal-duplicate-different-event-id", "deal_add",
                   deal_ticket=9001, order_ticket=7001, volume=0.01,
                   entry="IN", position_id=8001))
        self.assertAlmostEqual(f.filled_volume, 0.01)

    def test_wrong_order_deal_is_ignored(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f, order=9999)
        self.assertEqual(f.filled_volume, 0.0)

    def test_partial_fill_followed_by_cancel_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f, volume=0.004)
        f.apply(ev("terminal", "order_terminal", order_ticket=7001, status="CANCELLED"))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertEqual(f.halt_reason, "PARTIAL_FILL_REQUIRES_RECONCILIATION")
        self.assertAlmostEqual(f.filled_volume, 0.004)

    def test_partial_fill_followed_by_reject_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f, volume=0.005)
        f.apply(ev("terminal", "order_terminal", order_ticket=7001, status="REJECTED"))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)

    def test_full_fill_without_server_sl_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("position", "position_snapshot", exists=True,
                   volume=0.01, sl=0.0, position_id=8001))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertEqual(f.halt_reason, "SERVER_STOP_MISSING")

    def test_full_fill_with_server_sl_is_protected(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("position", "position_snapshot", exists=True,
                   volume=0.01, sl=1.09900, position_id=8001))
        self.assertEqual(f.state, State.OPEN_PROTECTED)
        self.assertFalse(f.can_submit)

    def test_missing_position_without_exit_history_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("position", "position_snapshot", exists=False,
                   closed_history_confirmed=False))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertEqual(f.halt_reason, "POSITION_MISSING_WITHOUT_EXIT_HISTORY")

    def test_closed_requires_reconciled_exit_volume_and_no_position(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("exit", "exit_deal", deal_ticket=9002, volume=0.01))
        f.apply(ev("position", "position_snapshot", exists=False,
                   closed_history_confirmed=True))
        self.assertEqual(f.state, State.CLOSED_CONFIRMED)

    def test_exit_volume_mismatch_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("exit", "exit_deal", deal_ticket=9002, volume=0.005))
        f.apply(ev("position", "position_snapshot", exists=False,
                   closed_history_confirmed=True))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertEqual(f.halt_reason, "EXIT_VOLUME_MISMATCH")

    def test_exact_adverse_deviation_boundary_passes(self):
        f = self.fresh()
        f.apply(ev("deviation", "deviation_check", adverse_points=5.0))
        self.assertFalse(f.halt_reason)
        self.assertEqual(f.adverse_points, 5.0)

    def test_adverse_deviation_above_boundary_halts(self):
        f = self.fresh()
        f.apply(ev("deviation", "deviation_check", adverse_points=5.000001))
        self.assertEqual(f.halt_reason, "POST_FILL_ADVERSE_DEVIATION")

    def test_risk_exactly_at_cap_passes(self):
        f = self.fresh()
        self.record_intent(f, risk=20.0, balance=1000.0)
        self.assertFalse(f.halt_reason)

    def test_risk_above_cap_halts(self):
        f = self.fresh()
        self.record_intent(f, risk=20.000001, balance=1000.0)
        self.assertEqual(f.halt_reason, "PER_TRADE_RISK_LIMIT")

    def test_unknown_send_result_halts_and_latches(self):
        f = self.fresh()
        self.record_intent(f)
        f.apply(ev("send", "send_result", call_ok=False, order_ticket=0))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertFalse(f.can_submit)

    def test_no_second_intent_after_first_intent(self):
        f = self.fresh()
        self.record_intent(f)
        f.apply(ev("intent-second", "intent_recorded", volume=0.01,
                   reference_price=1.1, balance=1000.0, estimated_risk=10.0))
        self.assertEqual(f.halt_reason, "DUPLICATE_OR_INVALID_INTENT")
        self.assertFalse(f.can_submit)

    def test_no_submission_after_halt_even_if_later_ack_arrives(self):
        f = self.fresh()
        self.record_intent(f, risk=25.0)
        self.ack(f)
        self.assertFalse(f.can_submit)
        self.assertTrue(f.halt_reason)

    def test_overfill_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f, volume=0.011)
        self.assertEqual(f.halt_reason, "OVERFILL")

    def test_position_volume_mismatch_halts(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("position", "position_snapshot", exists=True,
                   volume=0.005, sl=1.099, position_id=8001))
        self.assertEqual(f.halt_reason, "POSITION_VOLUME_MISMATCH")

    def test_duplicate_event_id_is_idempotent(self):
        f = self.fresh()
        e = ev("same", "intent_recorded", volume=0.01,
               reference_price=1.1, balance=1000.0, estimated_risk=10.0)
        f.apply(e)
        before = f.state
        f.apply(e)
        self.assertEqual(f.state, before)
        self.assertEqual(len(f.seen_event_ids), 1)

    def test_event_ledger_dedupes_exit_deal_tickets(self):
        f = self.fresh()
        self.record_intent(f)
        self.ack(f)
        self.deal(f)
        f.apply(ev("exit-one", "exit_deal", deal_ticket=9002, volume=0.01))
        f.apply(ev("exit-two", "exit_deal", deal_ticket=9002, volume=0.01))
        self.assertAlmostEqual(f.exit_volume, 0.01)

    def test_unknown_event_fails_closed(self):
        f = self.fresh()
        f.apply(ev("bad", "surprise", anything=True))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertEqual(f.halt_reason, "UNKNOWN_EVENT_KIND")


if __name__ == "__main__":
    unittest.main()
