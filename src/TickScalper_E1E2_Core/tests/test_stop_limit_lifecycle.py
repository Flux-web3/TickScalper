import sys
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "model"))

from stop_limit_lifecycle import Event, PendingOrderLifecycle, State


def ev(event_id, kind, **data):
    return Event(event_id, kind, data)


def prepared(side="BUY", volume=0.01):
    if side == "BUY":
        trigger, limit, sl, tp = 1.10010, 1.10000, 1.09500, 1.11000
        ask, bid = 1.10000, 1.09980
    else:
        trigger, limit, sl, tp = 1.09970, 1.09980, 1.10480, 1.08980
        ask, bid = 1.10000, 1.09980
    f = PendingOrderLifecycle(
        requested_volume=volume, side=side, limit_price=limit,
        trigger_price=trigger, stop_loss=sl, take_profit=tp,
        symbol="EURUSD", magic=91001,
    )
    f.prepare(ev(
        "prepare", "prepare", intent_id="intent-001", symbol="EURUSD",
        magic=91001, side=side, requested_volume=volume,
        trigger_price=trigger, limit_price=limit, stop_loss=sl,
        take_profit=tp, current_ask=ask, current_bid=bid,
        expires_at=500, now=200, point=0.00001,
    ))
    return f


def start_and_ack(flow, ticket=7001, retcode=10008):
    flow.apply(ev("send-start", "send_started"))
    flow.apply(ev("send-result", "send_result", call_ok=True,
                  retcode=retcode, order_ticket=ticket))


def order_data(flow, status="PLACED", order_type=None, active=True, ticket=7001):
    if order_type is None:
        order_type = "BUY_STOP_LIMIT" if flow.side == "BUY" else "SELL_STOP_LIMIT"
    return dict(
        status=status, order_type=order_type, active=active,
        order_ticket=ticket, unique_correlation=True,
        symbol=flow.symbol, magic=flow.magic, volume=flow.requested_volume,
        trigger_price=flow.trigger_price, limit_price=flow.limit_price,
        stop_loss=flow.stop_loss, expires_at=flow.expires_at,
    )


class StopLimitLifecycleTests(unittest.TestCase):
    def test_prepare_validates_buy_stop_limit_geometry(self):
        f = prepared("BUY")
        self.assertEqual(f.state, State.PREPARED)
        self.assertFalse(f.can_submit)

    def test_prepare_validates_sell_stop_limit_geometry(self):
        f = prepared("SELL")
        self.assertEqual(f.state, State.PREPARED)

    def test_buy_limit_above_trigger_is_rejected(self):
        f = PendingOrderLifecycle(0.01, "BUY", 1.10020, 1.10010, 1.095)
        f.prepare(ev("p", "prepare", intent_id="intent-001", symbol="EURUSD",
                     magic=1, side="BUY", requested_volume=0.01,
                     trigger_price=1.10010, limit_price=1.10020,
                     stop_loss=1.095, expires_at=500, now=200))
        self.assertEqual(f.halt_reason, "STOP_LIMIT_PRICE_GEOMETRY_INVALID")

    def test_sell_limit_below_trigger_is_rejected(self):
        f = PendingOrderLifecycle(0.01, "SELL", 1.09960, 1.09970, 1.105)
        f.prepare(ev("p", "prepare", intent_id="intent-001", symbol="EURUSD",
                     magic=1, side="SELL", requested_volume=0.01,
                     trigger_price=1.09970, limit_price=1.09960,
                     stop_loss=1.105, expires_at=500, now=200))
        self.assertEqual(f.halt_reason, "STOP_LIMIT_PRICE_GEOMETRY_INVALID")

    def test_expiry_must_be_finite_and_future(self):
        f = PendingOrderLifecycle(0.01, "BUY", 1.1, 1.1001, 1.095)
        f.prepare(ev("p", "prepare", intent_id="intent-001", symbol="EURUSD",
                     magic=1, side="BUY", requested_volume=0.01,
                     trigger_price=1.1001, limit_price=1.1,
                     stop_loss=1.095, expires_at=200, now=200))
        self.assertIn("EXPIRY", f.halt_reason)

    def test_ordercheck_or_prepared_state_is_not_a_broker_order(self):
        f = prepared()
        self.assertIsNone(f.order_ticket)
        self.assertEqual(f.filled_volume, 0.0)
        self.assertNotEqual(f.state, State.WORKING)

    def test_send_started_is_durable_and_one_shot(self):
        f = prepared()
        f.apply(ev("send-start", "send_started"))
        self.assertEqual(f.state, State.SENDING)
        f.apply(ev("send-start-2", "send_started"))
        self.assertEqual(f.halt_reason, "SEND_WITHOUT_SINGLE_PREPARE")

    def test_placed_retcode_with_ticket_is_ack_not_fill(self):
        f = prepared()
        start_and_ack(f)
        self.assertEqual(f.state, State.ACKNOWLEDGED)
        self.assertEqual(f.order_ticket, 7001)
        self.assertEqual(f.filled_volume, 0.0)

    def test_send_done_without_correlated_ticket_is_unknown(self):
        f = prepared()
        f.apply(ev("send-start", "send_started"))
        f.apply(ev("send-result", "send_result", call_ok=True,
                   retcode=10009, order_ticket=0))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertFalse(f.can_submit)

    def test_uncertain_send_is_never_retried(self):
        f = prepared()
        f.apply(ev("send-start", "send_started"))
        f.apply(ev("send-result", "send_result", call_ok=False,
                   retcode=0, order_ticket=0))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertFalse(f.can_submit)

    def test_active_stop_limit_order_becomes_working(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("order", "order_snapshot", **order_data(f)))
        self.assertEqual(f.state, State.WORKING)
        self.assertTrue(f.active_order_confirmed)

    def test_stop_limit_activation_is_still_not_a_fill(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("order", "order_snapshot", **order_data(f)))
        f.apply(ev("activated", "activation", order_ticket=7001,
                   active_limit_order=True))
        self.assertEqual(f.state, State.ACTIVATED)
        self.assertEqual(f.filled_volume, 0.0)

    def test_activated_limit_order_must_match_direction(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("order", "order_snapshot", **order_data(
            f, order_type="SELL_LIMIT")))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)

    def test_order_snapshot_identity_mismatch_halts(self):
        f = prepared()
        start_and_ack(f)
        row = order_data(f)
        row["magic"] += 1
        f.apply(ev("order", "order_snapshot", **row))
        self.assertEqual(f.halt_reason, "BROKER_ORDER_IDENTITY_OR_PRICE_MISMATCH")

    def test_matching_entry_deal_confirms_fill_not_protection(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        self.assertEqual(f.state, State.FILLED_UNPROTECTED)
        self.assertEqual(f.filled_volume, 0.01)

    def test_buy_fill_above_protected_limit_halts(self):
        f = prepared("BUY")
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.10001, position_id=8001))
        self.assertEqual(f.halt_reason, "FILL_BREACHED_PROTECTED_LIMIT_PRICE")

    def test_sell_fill_below_protected_limit_halts(self):
        f = prepared("SELL")
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09979, position_id=8001))
        self.assertEqual(f.halt_reason, "FILL_BREACHED_PROTECTED_LIMIT_PRICE")

    def test_duplicate_deal_ticket_does_not_double_count(self):
        f = prepared()
        start_and_ack(f)
        data = dict(order_ticket=7001, deal_ticket=9001, entry="IN",
                    volume=0.01, price=1.09999, position_id=8001)
        f.apply(ev("deal-1", "deal_add", **data))
        f.apply(ev("deal-duplicate", "deal_add", **data))
        self.assertAlmostEqual(f.filled_volume, 0.01)

    def test_wrong_order_deal_is_not_attributed(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("wrong", "deal_add", order_ticket=9999, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        self.assertEqual(f.filled_volume, 0.0)
        self.assertEqual(f.state, State.ACKNOWLEDGED)

    def test_deal_before_ticket_requires_recovery_correlation(self):
        f = prepared()
        f.apply(ev("orphan", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        f.apply(ev("recovery", "recovery_candidates",
                   candidates=[order_data(f)]))
        self.assertEqual(f.state, State.FILLED_UNPROTECTED)
        self.assertEqual(f.filled_volume, 0.01)

    def test_duplicate_or_ambiguous_recovery_candidates_halt(self):
        f = prepared()
        f.apply(ev("send-start", "send_started"))
        f.apply(ev("recovery", "recovery_candidates",
                   candidates=[order_data(f), order_data(f, ticket=7002)]))
        self.assertEqual(f.halt_reason, "RECOVERY_ORDER_MISSING_OR_AMBIGUOUS")

    def test_partial_fill_halts_and_preserves_exposure(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.004, price=1.09999, position_id=8001))
        f.apply(ev("cancel", "cancel_request"))
        self.assertEqual(f.state, State.CANCEL_REQUESTED)
        self.assertEqual(f.halt_reason, "PARTIAL_FILL_REQUIRES_RECONCILIATION")
        self.assertAlmostEqual(f.filled_volume, 0.004)
        self.assertFalse(f.no_fill_release_allowed)

    def test_cancel_ack_is_not_proof_order_is_gone(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("order", "order_snapshot", **order_data(f)))
        f.apply(ev("cancel", "cancel_request"))
        f.apply(ev("cancel-result", "cancel_result", call_ok=True, retcode=10009))
        self.assertEqual(f.state, State.CANCEL_ACKNOWLEDGED)
        self.assertTrue(f.active_order_confirmed)
        self.assertFalse(f.no_fill_release_allowed)

    def test_cancel_unknown_is_not_retried(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("order", "order_snapshot", **order_data(f)))
        f.apply(ev("cancel", "cancel_request"))
        f.apply(ev("cancel-result", "cancel_result", call_ok=False, retcode=0))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        f.apply(ev("cancel-again", "cancel_request"))
        self.assertIn("UNKNOWN", f.halt_reason)

    def test_cancelled_no_fill_requires_terminal_order_confirmation(self):
        f = prepared()
        start_and_ack(f)
        row = order_data(f, status="CANCELLED", active=False)
        f.apply(ev("terminal", "order_snapshot", **row))
        self.assertEqual(f.state, State.CANCELLED_NO_FILL)
        self.assertTrue(f.no_fill_release_allowed)

    def test_expired_no_fill_releases_only_after_history_snapshot(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("expired", "order_snapshot",
                   **order_data(f, status="EXPIRED", active=False)))
        self.assertEqual(f.state, State.CANCELLED_NO_FILL)
        self.assertTrue(f.no_fill_release_allowed)

    def test_terminal_partial_fill_never_releases_reservation(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.004, price=1.09999, position_id=8001))
        f.apply(ev("terminal", "order_snapshot",
                   **order_data(f, status="CANCELLED", active=False)))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertFalse(f.no_fill_release_allowed)

    def test_order_reported_filled_without_deal_evidence_halts(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("terminal", "order_snapshot",
                   **order_data(f, status="FILLED", active=False)))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)

    def test_full_fill_requires_exact_position_identity_volume_sl_and_tp(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        f.apply(ev("position", "position_snapshot", exists=True,
                   position_id=8001, magic=91001, symbol="EURUSD", side="BUY",
                   volume=0.01, sl=1.095, tp=1.110))
        self.assertEqual(f.state, State.OPEN_PROTECTED)

    def test_missing_server_stop_or_take_profit_halts(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        f.apply(ev("position", "position_snapshot", exists=True,
                   position_id=8001, magic=91001, symbol="EURUSD", side="BUY",
                   volume=0.01, sl=0.0, tp=1.110))
        self.assertEqual(f.state, State.UNKNOWN_HALTED)
        self.assertEqual(f.halt_reason, "SERVER_STOP_MISSING_OR_MISMATCH")

    def test_restart_restores_no_retry_state_and_ticket(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("order", "order_snapshot", **order_data(f)))
        restored = PendingOrderLifecycle.restore(f.snapshot())
        self.assertEqual(restored.order_ticket, 7001)
        self.assertEqual(restored.state, State.WORKING)
        self.assertFalse(restored.can_submit)

    def test_duplicate_event_id_is_idempotent(self):
        f = prepared()
        start_and_ack(f)
        data = dict(order_ticket=7001, deal_ticket=9001, entry="IN",
                    volume=0.01, price=1.09999, position_id=8001)
        f.apply(ev("same", "deal_add", **data))
        f.apply(ev("same", "deal_add", **data))
        self.assertAlmostEqual(f.filled_volume, 0.01)

    def test_missing_position_without_exit_history_halts(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        f.apply(ev("position", "position_snapshot", exists=False,
                   closed_history_confirmed=False))
        self.assertEqual(f.halt_reason, "POSITION_MISSING_WITHOUT_EXIT_HISTORY")

    def test_closed_requires_reconciled_exit_volume(self):
        f = prepared()
        start_and_ack(f)
        f.apply(ev("deal", "deal_add", order_ticket=7001, deal_ticket=9001,
                   entry="IN", volume=0.01, price=1.09999, position_id=8001))
        f.apply(ev("exit", "exit_deal", deal_ticket=9002, volume=0.01))
        f.apply(ev("closed", "closed_history", no_live_position=True,
                   history_reconciled=True, volume_tolerance=1e-8))
        self.assertEqual(f.state, State.CLOSED_CONFIRMED)


if __name__ == "__main__":
    unittest.main()
