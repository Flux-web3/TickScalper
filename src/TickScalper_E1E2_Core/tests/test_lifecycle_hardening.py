"""Deterministic E1/E2 lifecycle fault-injection scenarios (reference model).

Each scenario asserts: durable journal state, assumed broker evidence,
reservation state/amount, whether a broker request was sent, whether a
cancellation was sent, HALT latch, whether exposure was released, and that a
restart (a fresh, stateless adapter over the same durable stores) reaches the
same safe outcome without any additional broker request.

Model only: no MetaTrader, no broker, no orders. See
model/durable_reconciliation.py for how the model is bound to the MQL5 source.
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "model"))

from durable_reconciliation import (  # noqa: E402
    Adapter, Broker, FaultPlan, Journal, JournalRow, Ledger, TERMINAL, TRANSITIONS,
)

I = "DEMO_E1_TEST_0001"
VOL = 0.02
RISK = 4.0


class World:
    def __init__(self, broker: Broker | None = None, **faults: int) -> None:
        self.faults = FaultPlan(**faults)
        self.journal = Journal(self.faults)
        self.ledger = Ledger(self.faults)
        self.broker = broker or Broker()
        self.adapter = Adapter(self.journal, self.ledger, self.broker)

    def restart(self, **kw) -> Adapter:
        """New process: no in-memory state survives except journal/ledger/HALT."""
        self.ledger.halted = self.ledger.halt_stored
        self.adapter = Adapter(self.journal, self.ledger, self.broker, **kw)
        return self.adapter

    @property
    def row(self):
        return self.journal.rows.get(I)

    def calls(self) -> tuple[int, int]:
        return self.broker.order_send_calls, self.broker.remove_calls


class LifecycleScenarioBase(unittest.TestCase):
    def assertReserved(self, w: World, state: str, amount: float = RISK) -> None:
        self.assertEqual(w.ledger.state[I], state)
        self.assertAlmostEqual(w.ledger.open_risk(), amount)

    def assertReleased(self, w: World) -> None:
        self.assertEqual(w.ledger.state[I], "RELEASED")
        self.assertAlmostEqual(w.ledger.open_risk(), 0.0)

    def assertRestartStable(self, w: World, expect_state: str, **kw) -> None:
        """Two restarts + reconciliations: no new broker request, same durable state."""
        before = w.calls()
        halted = w.ledger.halted
        for _ in range(2):
            w.restart(**kw).reconcile(I)
        self.assertEqual(w.calls(), before, "restart must not send any broker request")
        self.assertEqual(w.row.state, expect_state)
        if halted:
            self.assertTrue(w.ledger.halted, "HALT must never clear on restart")

    def submitted(self, **faults) -> World:
        w = World(**faults)
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertTrue(r.ok, r.note)
        self.assertEqual(w.row.state, "ACKNOWLEDGED")
        return w


class SubmissionScenarios(LifecycleScenarioBase):
    def test_01_ordercheck_rejection_before_submission(self):
        w = World(Broker(order_check_ok=False))
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(r.state, "REJECTED")
        self.assertEqual(w.calls(), (0, 0))
        self.assertEqual(w.row.state, "ABORTED")
        self.assertReleased(w)
        self.assertFalse(w.ledger.halted)
        self.assertRestartStable(w, "ABORTED")

    def test_02_ordersend_definitive_rejection(self):
        w = World(Broker(send_outcome="REJECT"))
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(r.state, "REJECTED")
        self.assertEqual(w.calls(), (1, 0))
        self.assertEqual(w.row.state, "REJECTED_NO_FILL")
        self.assertReleased(w)
        self.assertFalse(w.ledger.halted)
        self.assertRestartStable(w, "REJECTED_NO_FILL")

    def test_03_ordersend_timeout_unknown_outcome_never_resent(self):
        w = World(Broker(send_outcome="TIMEOUT"))
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertEqual(w.calls(), (1, 0))
        self.assertEqual(w.row.state, "UNKNOWN_HALTED")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")
        # No evidence of any order: reconciliation keeps HALT and reservation.
        w.restart().reconcile(I)
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "UNKNOWN")
        # A second submit attempt for the same intent is refused before sending.
        self.assertFalse(w.adapter.submit_once(I, VOL, RISK).ok)
        self.assertEqual(w.calls(), (1, 0))

    def test_04_acknowledgement_is_not_a_fill(self):
        w = self.submitted()
        self.assertReserved(w, "SUBMITTED")
        self.assertEqual(w.row.filled_volume, 0.0)
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "SUBMITTED")
        self.assertEqual(w.row.state, "WORKING")
        self.assertReserved(w, "SUBMITTED")

    def test_05_pending_order_remains_active(self):
        w = self.submitted()
        for _ in range(3):
            w.adapter.reconcile(I)
        self.assertEqual(w.row.state, "WORKING")
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "SUBMITTED")
        self.assertFalse(w.ledger.halted)

    def test_06_stop_limit_activation_keeps_same_ticket(self):
        w = self.submitted()
        ticket = w.row.order_ticket
        w.broker.activate(ticket)
        w.adapter.reconcile(I)
        self.assertEqual(w.row.state, "ACTIVATED")
        self.assertEqual(w.row.order_ticket, ticket)
        self.assertReserved(w, "SUBMITTED")
        self.assertRestartStable(w, "ACTIVATED")

    def test_07_full_fill_becomes_protected_with_reservation_retained(self):
        w = self.submitted()
        w.broker.activate(w.row.order_ticket)
        w.broker.fill(w.row.order_ticket, VOL)
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "POSITION_VISIBLE")
        self.assertEqual(w.row.state, "PROTECTED")
        self.assertReserved(w, "VISIBLE")
        self.assertFalse(w.ledger.halted)
        self.assertRestartStable(w, "PROTECTED")


class PartialFillAndCancelScenarios(LifecycleScenarioBase):
    def partial(self) -> World:
        w = self.submitted()
        w.broker.activate(w.row.order_ticket)
        w.broker.fill(w.row.order_ticket, 0.01)
        return w

    def test_08_partial_fill_halts_keeps_full_reservation_and_sends_nothing(self):
        w = self.partial()
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "PARTIAL")
        self.assertIn("OPERATOR_CANCEL_REQUIRED", r.note)
        self.assertEqual(w.row.state, "PARTIAL_FILL")
        self.assertAlmostEqual(w.row.filled_volume, 0.01)
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN", RISK)  # no undercount after partial
        self.assertEqual(w.calls(), (1, 0))
        # Periodic reconciliation (the timer) must never auto-cancel the remainder.
        for _ in range(5):
            w.adapter.reconcile(I)
        self.assertEqual(w.calls(), (1, 0))
        self.assertEqual(w.row.state, "PARTIAL_FILL")

    def test_09_partial_fill_then_exactly_one_operator_remainder_cancel(self):
        w = self.partial()
        w.adapter.reconcile(I)
        r = w.adapter.cancel_once(I)
        self.assertTrue(r.ok)
        self.assertEqual(w.calls(), (1, 1))
        self.assertEqual(w.row.state, "CANCEL_ACKNOWLEDGED")
        w.broker.terminate(w.row.order_ticket, "CANCELED")
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "POSITION_VISIBLE")
        self.assertEqual(w.row.state, "PROTECTED")
        self.assertTrue(w.ledger.halted, "partial fill keeps the account HALTED for review")
        self.assertReserved(w, "VISIBLE", RISK)
        self.assertRestartStable(w, "PROTECTED")

    def test_10_duplicate_cancellation_attempt_is_refused(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        self.assertTrue(w.adapter.cancel_once(I).ok)
        second = w.adapter.cancel_once(I)
        self.assertFalse(second.ok)
        self.assertEqual(second.note, "PENDING_CANCEL_STATE_DOES_NOT_ALLOW_ONE_SHOT_CANCEL")
        self.assertEqual(w.calls(), (1, 1))
        # Also after restart.
        self.assertFalse(w.restart().cancel_once(I).ok)
        self.assertEqual(w.calls(), (1, 1))

    def test_11_cancel_acknowledgement_without_terminal_proof_keeps_reservation(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        w.adapter.cancel_once(I)
        # Broker acknowledged but the order is still visible.
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "CLOSING")
        self.assertEqual(w.row.state, "CANCEL_ACKNOWLEDGED")
        self.assertReserved(w, "SUBMITTED")
        self.assertEqual(w.calls(), (1, 1))
        self.assertRestartStable(w, "CANCEL_ACKNOWLEDGED")

    def test_12_expiry_without_fill_releases_only_after_terminal_history(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        w.broker.terminate(w.row.order_ticket, "EXPIRED")
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "REJECTED")
        self.assertEqual(w.row.state, "CANCELLED_NO_FILL")
        self.assertReleased(w)
        self.assertFalse(w.ledger.halted)
        self.assertRestartStable(w, "CANCELLED_NO_FILL")

    def test_13_terminal_no_fill_proof_after_cancel(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        w.adapter.cancel_once(I)
        w.broker.terminate(w.row.order_ticket, "CANCELED")
        w.adapter.reconcile(I)
        self.assertEqual(w.row.state, "CANCELLED_NO_FILL")
        self.assertReleased(w)
        self.assertEqual(w.calls(), (1, 1))

    def test_13b_order_absent_from_history_is_not_no_fill_proof(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        del w.broker.active[w.row.order_ticket]  # vanished without history evidence
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")


class RestartScenarios(LifecycleScenarioBase):
    def test_14_restart_while_prepared_keeps_reservation_and_halts(self):
        w = World(journal_fail_SENDING=0)
        w.ledger.reserve(I, RISK)
        w.journal.store_prepared(I, VOL, "POLICY_A")  # crash before OrderCheck
        r = w.restart().reconcile(I)
        self.assertEqual(r.state, "MANUAL_INTERVENTION")
        self.assertEqual(w.row.state, "PREPARED")
        self.assertEqual(w.calls(), (0, 0))
        self.assertReserved(w, "RESERVED")
        self.assertTrue(w.ledger.halted)
        self.assertRestartStable(w, "PREPARED")

    def test_14b_committed_release_is_completed_without_a_new_release(self):
        w = World()
        w.ledger.reserve(I, RISK)
        w.journal.store_prepared(I, VOL, "POLICY_A")
        w.ledger.release_presend(I)  # stop between the release and the journal row
        self.assertEqual(w.restart().reconcile(I).state, "REJECTED")
        self.assertEqual(w.row.state, "ABORTED")
        self.assertFalse(w.ledger.halted)

    def test_15_restart_while_sending_with_order_placed(self):
        w = World(Broker(send_outcome="TIMEOUT_SILENT_PLACED"), crash_after_sending=1)
        with self.assertRaises(SystemExit):
            w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(w.row.state, "SENDING")
        self.assertEqual(w.calls(), (0, 0))
        # Simulate the broker having accepted it in the window.
        w.broker.active[5001] = {"type": "STOP_LIMIT", "current": VOL, "initial": VOL}
        r = w.restart().reconcile(I)
        self.assertEqual(r.state, "SUBMITTED")
        self.assertEqual(w.row.state, "WORKING")  # recovered via UNKNOWN_HALTED
        self.assertIn(("DEMO_E1_TEST_0001", "UNKNOWN_HALTED"), w.journal.events)
        self.assertTrue(w.ledger.halted)
        self.assertEqual(w.calls(), (0, 0), "never resend after restart in SENDING")
        self.assertReserved(w, "UNKNOWN")

    def test_15b_restart_while_sending_with_no_order_keeps_halt_and_reservation(self):
        w = World(crash_after_sending=1)
        with self.assertRaises(SystemExit):
            w.adapter.submit_once(I, VOL, RISK)
        r = w.restart().reconcile(I)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertEqual(w.row.state, "UNKNOWN_HALTED")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")
        self.assertRestartStable(w, "UNKNOWN_HALTED")

    def test_16_restart_while_submitted(self):
        w = self.submitted()
        self.assertRestartStable(w, "WORKING")
        self.assertReserved(w, "SUBMITTED")

    def test_17_restart_after_activation(self):
        w = self.submitted()
        w.broker.activate(w.row.order_ticket)
        w.restart().reconcile(I)
        self.assertEqual(w.row.state, "ACTIVATED")
        self.assertRestartStable(w, "ACTIVATED")

    def test_18_restart_after_partial_fill(self):
        w = self.submitted()
        w.broker.activate(w.row.order_ticket)
        w.broker.fill(w.row.order_ticket, 0.01)
        w.restart().reconcile(I)
        self.assertEqual(w.row.state, "PARTIAL_FILL")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN", RISK)
        self.assertRestartStable(w, "PARTIAL_FILL")

    def test_19_restart_during_cancellation_never_resends_cancel(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        w.broker.remove_outcome = "TIMEOUT"
        r = w.adapter.cancel_once(I)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertEqual(w.row.state, "UNKNOWN_HALTED")
        self.assertTrue(w.ledger.halted)
        self.assertEqual(w.calls(), (1, 1))
        self.assertFalse(w.restart().cancel_once(I).ok)
        self.assertEqual(w.calls(), (1, 1))
        # Broker later shows the order cancelled: evidence-based release.
        w.broker.terminate(w.row.order_ticket, "CANCELED")
        w.adapter.reconcile(I)
        self.assertEqual(w.row.state, "CANCELLED_NO_FILL")
        self.assertReleased(w)
        self.assertTrue(w.ledger.halted, "HALT stays latched after evidence-based release")


class PreparedOutcomeUncertain(LifecycleScenarioBase):
    """The order may be at the broker although only PREPARED and RESERVED are left."""

    def lost_evidence(self, **faults) -> tuple[World, int]:
        w = self.submitted(**faults)
        ticket = w.row.order_ticket
        w.journal.rows[I] = JournalRow(I, VOL, "POLICY_A")
        w.ledger.state[I] = "RESERVED"
        return w, ticket

    def assertBlocked(self, w: World, passes: int = 3) -> None:
        for _ in range(passes):
            r = w.restart().reconcile(I)
            self.assertFalse(r.ok)
            self.assertEqual(r.state, "MANUAL_INTERVENTION")
            self.assertEqual(w.row.state, "PREPARED")
            self.assertReserved(w, "RESERVED")
            self.assertTrue(w.ledger.halted)
        for intent in (I, "DEMO_E1_TEST_0002"):
            self.assertFalse(w.restart().submit_once(intent, VOL, RISK).ok)
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "RESERVED")

    def test_order_active_after_evidence_loss(self):
        self.assertBlocked(self.lost_evidence()[0])

    def test_accepted_order_not_visible_anywhere(self):
        w, ticket = self.lost_evidence()
        order = w.broker.active.pop(ticket)
        self.assertBlocked(w)
        w.broker.active[ticket] = order  # becomes visible later
        self.assertBlocked(w)

    def test_order_filled_and_closed(self):
        w, ticket = self.lost_evidence()
        w.broker.fill(ticket, VOL)
        w.broker.close_position(9001)
        self.assertBlocked(w)

    def test_position_not_visible(self):
        w, ticket = self.lost_evidence()
        w.broker.fill(ticket, VOL)
        w.broker.positions.clear()
        self.assertBlocked(w)

    def test_partial_and_delayed_evidence(self):
        w, ticket = self.lost_evidence()
        w.broker.fill(ticket, 0.01)
        w.broker.history_available = False
        self.assertBlocked(w)
        w.broker.history_available = True
        self.assertBlocked(w)

    def test_missing_ledger_row(self):
        w, _ = self.lost_evidence()
        del w.ledger.state[I]
        self.assertFalse(w.restart().reconcile(I).ok)
        self.assertEqual(w.row.state, "PREPARED")
        self.assertTrue(w.ledger.halted)
        self.assertFalse(w.restart().submit_once("DEMO_E1_TEST_0002", VOL, RISK).ok)
        self.assertEqual(w.calls(), (1, 0))

    def test_second_submission_without_any_reconciliation(self):
        w, _ = self.lost_evidence()
        self.assertFalse(w.ledger.halted)
        self.assertFalse(w.restart().submit_once("DEMO_E1_TEST_0002", VOL, RISK).ok)
        self.assertTrue(w.ledger.halted)
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "RESERVED")

    def test_halt_that_cannot_be_stored_still_blocks_after_restart(self):
        w, _ = self.lost_evidence(halt_store_fail=-1)
        self.assertFalse(w.restart().reconcile(I).ok)
        self.assertTrue(w.ledger.halted)
        a = w.restart()
        self.assertFalse(w.ledger.halted, "the HALT was lost with the stopped program")
        self.assertFalse(a.submit_once("DEMO_E1_TEST_0002", VOL, RISK).ok)
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "RESERVED")

    def test_committed_release_is_not_completed_while_exposure_is_visible(self):
        w, _ = self.lost_evidence()
        w.ledger.release_presend(I)
        self.assertFalse(w.restart().reconcile(I).ok)
        self.assertEqual(w.row.state, "PREPARED")
        self.assertTrue(w.ledger.halted)


class PersistenceAndEvidenceFaults(LifecycleScenarioBase):
    def test_20_corrupt_journal_record_fails_closed(self):
        w = self.submitted(journal_torn_write=0)
        w.faults.remaining["journal_torn_write"] = 1
        w.adapter.reconcile(I)  # WORKING write is torn
        self.assertTrue(w.journal.corrupt)
        r = w.restart().reconcile(I)
        self.assertEqual(r.state, "MANUAL_INTERVENTION")
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "UNKNOWN")  # torn WORKING write latched HALT
        with self.assertRaises(IOError):
            w.adapter.cancel_once(I)
        self.assertEqual(w.calls(), (1, 0))

    def test_21_duplicate_and_out_of_order_history_is_idempotent(self):
        w = self.submitted()
        t = w.row.order_ticket
        w.broker.activate(t)
        w.broker.fill(t, VOL, deal=7100)
        w.broker.deals.insert(0, dict(w.broker.deals[-1]))  # duplicate row, earlier position
        w.adapter.reconcile(I)
        self.assertAlmostEqual(w.row.filled_volume, VOL)
        self.assertEqual(w.row.state, "PROTECTED")
        self.assertFalse(w.ledger.halted)

    def test_22_conflicting_position_identity_halts(self):
        w = self.submitted()
        t = w.row.order_ticket
        w.broker.activate(t)
        w.broker.fill(t, 0.01, position_id=9001)
        w.broker.fill(t, 0.01, position_id=9002)
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertEqual(w.row.state, "UNKNOWN_HALTED")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")

    def test_23_unexpected_manual_account_activity_halts_without_action(self):
        w = self.submitted()
        w.broker.manual_foreign_order = True
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertTrue(w.ledger.halted)
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "UNKNOWN")

    def test_24_lock_contention_before_send_sends_nothing(self):
        w = World(journal_lock_busy=1)
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(r.state, "MANUAL_INTERVENTION")
        self.assertEqual(w.calls(), (0, 0))
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "RESERVED")  # never released on an unproven state

    def test_24b_lock_contention_after_ack_latches_unknown_and_recovers_by_evidence(self):
        w = World(journal_lock_busy=0)
        w.faults.remaining["journal_fail_ACKNOWLEDGED"] = 1
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertEqual(w.row.state, "SENDING")
        w.restart().reconcile(I)
        self.assertEqual(w.row.state, "WORKING")
        self.assertEqual(w.calls(), (1, 0))
        self.assertTrue(w.ledger.halted)

    def test_25_failed_reservation_release_keeps_exposure_and_record(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        w.broker.terminate(w.row.order_ticket, "EXPIRED")
        w.faults.remaining["release_fail"] = 1
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "MANUAL_INTERVENTION")
        self.assertEqual(w.row.state, "WORKING")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")
        # Next pass with evidence complete releases; no double release.
        w.adapter.reconcile(I)
        self.assertReleased(w)
        w.adapter.reconcile(I)
        self.assertReleased(w)
        self.assertNotIn("RELEASED_TWICE", w.ledger.halt_reasons)

    def test_26_failed_journal_append_before_send_never_sends(self):
        w = World(journal_fail_SENDING=1)
        r = w.adapter.submit_once(I, VOL, RISK)
        self.assertEqual(r.note, "NO_ORDER_SENT_JOURNAL_SENDING_WRITE_FAILED")
        self.assertEqual(w.calls(), (0, 0))
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")
        # Restart from PREPARED: release is refused (reservation already UNKNOWN), HALT kept.
        w.restart().reconcile(I)
        self.assertEqual(w.row.state, "PREPARED")
        self.assertReserved(w, "UNKNOWN")
        self.assertEqual(w.calls(), (0, 0))

    def test_27_persistent_halt_blocks_new_submission_and_is_never_cleared(self):
        w = World(Broker(send_outcome="TIMEOUT"))
        w.adapter.submit_once(I, VOL, RISK)
        self.assertTrue(w.ledger.halted)
        a = w.restart()
        r = a.submit_once("DEMO_E1_TEST_0002", VOL, RISK)
        self.assertFalse(r.ok)
        self.assertEqual(w.calls(), (1, 0))
        for _ in range(3):
            w.restart().reconcile(I)
        self.assertTrue(w.ledger.halted)
        self.assertFalse(hasattr(w.ledger, "clear_halt"), "model exposes no HALT clear")

    def test_28_repeated_reconciliation_has_no_duplicate_side_effects(self):
        w = self.submitted()
        t = w.row.order_ticket
        w.broker.activate(t)
        w.broker.fill(t, VOL)
        w.adapter.reconcile(I)
        events = list(w.journal.events)
        for _ in range(10):
            w.adapter.reconcile(I)
        self.assertEqual(w.journal.events, events, "no duplicate journal transitions")
        self.assertEqual(w.calls(), (1, 0))
        self.assertReserved(w, "VISIBLE")


class ProtectedCloseRegression(LifecycleScenarioBase):
    """Defect D2: PROTECTED -> server SL/TP close used to latch a permanent HALT."""

    def protected(self) -> World:
        w = self.submitted()
        w.broker.activate(w.row.order_ticket)
        w.broker.fill(w.row.order_ticket, VOL)
        w.adapter.reconcile(I)
        self.assertEqual(w.row.state, "PROTECTED")
        return w

    def test_server_side_close_with_history_releases_exposure(self):
        w = self.protected()
        w.broker.close_position(9001)
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "FLAT_RECONCILED")
        self.assertEqual(w.row.state, "CLOSED_CONFIRMED")
        self.assertReleased(w)
        self.assertFalse(w.ledger.halted)
        self.assertRestartStable(w, "CLOSED_CONFIRMED")

    def test_position_missing_without_exit_history_keeps_exposure(self):
        w = self.protected()
        w.broker.positions.pop(9001)  # gone, but no exit history
        r = w.adapter.reconcile(I)
        self.assertEqual(r.state, "UNKNOWN")
        self.assertTrue(w.ledger.halted)
        self.assertReserved(w, "UNKNOWN")
        w.broker.closed_positions.add(9001)  # history arrives later
        w.adapter.reconcile(I)
        self.assertEqual(w.row.state, "CLOSED_CONFIRMED")
        self.assertReleased(w)
        self.assertTrue(w.ledger.halted, "earlier HALT remains latched")

    def test_wrong_account_never_releases(self):
        w = self.protected()
        w.broker.close_position(9001)
        r = w.restart(account_ok=False).reconcile(I)
        self.assertEqual(r.state, "MANUAL_INTERVENTION")
        self.assertReserved(w, "VISIBLE")


class CancelIdentityScenarios(LifecycleScenarioBase):
    def test_cancel_refused_for_policy_or_account_mismatch(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        self.assertFalse(w.restart(policy_id="POLICY_B").cancel_once(I).ok)
        self.assertFalse(w.restart(account_ok=False).cancel_once(I).ok)
        self.assertEqual(w.calls(), (1, 0))
        self.assertEqual(w.row.state, "WORKING")

    def test_cancel_refused_when_order_not_active(self):
        w = self.submitted()
        w.adapter.reconcile(I)
        w.broker.terminate(w.row.order_ticket, "EXPIRED")
        r = w.adapter.cancel_once(I)
        self.assertEqual(r.note, "CANCEL_NOT_SENT_TARGET_IDENTITY_UNPROVEN")
        self.assertEqual(w.row.state, "WORKING")  # durable record untouched
        self.assertEqual(w.calls(), (1, 0))


class ModelBindingTests(unittest.TestCase):
    def test_terminal_states_have_no_exit_in_source_table(self):
        for state in TERMINAL:
            self.assertEqual(TRANSITIONS[state], set(), state)

    def test_sending_cannot_jump_to_evidence_states_so_recovery_needs_unknown(self):
        self.assertNotIn("WORKING", TRANSITIONS["SENDING"])
        self.assertIn("UNKNOWN_HALTED", TRANSITIONS["SENDING"])
        self.assertIn("WORKING", TRANSITIONS["UNKNOWN_HALTED"])

    def test_no_transition_back_to_prepared_or_sending(self):
        for prior, nxt in TRANSITIONS.items():
            if prior != "PREPARED":
                self.assertNotIn("SENDING", nxt, prior)
            self.assertNotIn("PREPARED", nxt, prior)


if __name__ == "__main__":
    unittest.main()
