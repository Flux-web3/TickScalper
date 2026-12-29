"""Deterministic durable-state reference model of the E1 Stop-Limit adapter.

Purpose: fault-injection testing of the *durable* lifecycle (journal + E2
reservation ledger + persistent HALT) across broker interactions and process
restarts. It mirrors CSTR1PendingStopLimitAdapter after the 2026-12-29
hardening (SubmitPendingStopLimitOnce, CancelPendingOrderOnce,
ReconcilePendingOrder).

Binding to the real source (so this is not a free-standing re-implementation):
  * The journal transition table is *parsed* from
    MQL5/Include/STR1/Execution/STR1_PendingOrderJournal.mqh (ValidTransition)
    at import time; a source change changes the model.
  * tests/test_lifecycle_hardening_source_policy.py pins the source structure
    that this model assumes (call order, absence of broker calls in
    reconciliation, etc.).

Limits: this model does not execute MQL5, does not talk to MetaTrader and is
not evidence of broker behaviour. It never places, cancels or modifies orders.
"""
from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

CORE = Path(__file__).resolve().parents[1]
JOURNAL_SOURCE = CORE / "MQL5/Include/STR1/Execution/STR1_PendingOrderJournal.mqh"

TERMINAL = {"CANCELLED_NO_FILL", "REJECTED_NO_FILL", "ABORTED", "CLOSED_CONFIRMED"}
EPS = 1e-8


def parse_valid_transitions(text: str) -> dict[str, set[str]]:
    """Parse ValidTransition(prior,next) from the MQL5 journal source."""
    body = text.split("bool ValidTransition", 1)[1].split("bool SameImmutableFields", 1)[0]
    same_block, switch_block = body.split("switch(prior)", 1)
    same = set(re.findall(r"next==STR1_PENDING_([A-Z_]+)", same_block))
    table: dict[str, set[str]] = {}
    pending: list[str] = []
    for line in switch_block.splitlines():
        case = re.search(r"case STR1_PENDING_([A-Z_]+):", line)
        if case:
            pending.append(case.group(1))
            continue
        if "return" in line or "next==" in line:
            targets = set(re.findall(r"next==STR1_PENDING_([A-Z_]+)", line))
            if "return false" in line and pending:
                for prior in pending:
                    table.setdefault(prior, set())
                pending = []
                continue
            for prior in pending:
                table.setdefault(prior, set()).update(targets)
            if line.rstrip().endswith(");") and pending:
                pending = []
    for state in same:
        table.setdefault(state, set()).add(state)
    return table


TRANSITIONS = parse_valid_transitions(JOURNAL_SOURCE.read_text(encoding="utf-8"))


class FaultPlan:
    """Named one-shot or persistent faults injected at durable boundaries."""

    def __init__(self, **faults: int) -> None:
        self.remaining = dict(faults)  # name -> number of times to fire (-1 = always)

    def fire(self, name: str) -> bool:
        n = self.remaining.get(name, 0)
        if n == 0:
            return False
        if n > 0:
            self.remaining[name] = n - 1
        return True


@dataclass
class JournalRow:
    intent_id: str
    volume: float
    policy_id: str
    state: str = "PREPARED"
    order_ticket: int = 0
    filled_volume: float = 0.0
    position_id: int = 0
    position_ticket: int = 0


class Journal:
    """Append-only, fail-closed pending-order journal (durable across restarts)."""

    def __init__(self, faults: FaultPlan) -> None:
        self.rows: dict[str, JournalRow] = {}
        self.events: list[tuple[str, str]] = []
        self.corrupt = False
        self.faults = faults

    def _available(self) -> bool:
        return not self.corrupt and not self.faults.fire("journal_lock_busy")

    def store_prepared(self, intent_id: str, volume: float, policy_id: str) -> bool:
        if not self._available() or intent_id in self.rows:
            return False
        if self.faults.fire("journal_append_fail"):
            return False
        self.rows[intent_id] = JournalRow(intent_id, volume, policy_id)
        self.events.append((intent_id, "PREPARED"))
        return True

    def update(self, intent_id: str, state: str, order_ticket: int = 0, filled: float = 0.0,
               position_id: int = 0, position_ticket: int = 0) -> bool:
        if not self._available():
            return False
        row = self.rows.get(intent_id)
        if row is None or state not in TRANSITIONS.get(row.state, set()):
            return False
        if (row.order_ticket and order_ticket != row.order_ticket) or \
           (row.position_id and position_id != row.position_id) or \
           (row.position_ticket and position_ticket != row.position_ticket) or \
           filled + EPS < row.filled_volume or filled > row.volume + EPS:
            return False
        if self.faults.fire("journal_append_fail") or self.faults.fire(f"journal_fail_{state}"):
            return False
        if self.faults.fire("journal_torn_write"):
            self.corrupt = True  # torn final line: next load fails closed
            return False
        row.order_ticket = order_ticket or row.order_ticket
        row.position_id = position_id or row.position_id
        row.position_ticket = position_ticket or row.position_ticket
        row.filled_volume = filled
        row.state = state
        self.events.append((intent_id, state))
        return True

    def get(self, intent_id: str) -> JournalRow | None:
        if self.corrupt:
            raise IOError("PENDING_JOURNAL_RECORD_FIELDS_INVALID")
        return self.rows.get(intent_id)


class Ledger:
    """E2 reservation ledger plus persistent HALT (never cleared by this model)."""

    def __init__(self, faults: FaultPlan) -> None:
        self.state: dict[str, str] = {}
        self.risk: dict[str, float] = {}
        self.position_id: dict[str, int] = {}
        self.presend_released: set[str] = set()  # RELEASE recorded from RESERVED
        self.halted = False
        self.halt_stored = False  # what a restart can still read
        self.halt_reasons: list[str] = []
        self.faults = faults

    def reserve(self, intent_id: str, risk: float) -> bool:
        if self.halted or intent_id in self.state:
            return False
        self.state[intent_id] = "RESERVED"
        self.risk[intent_id] = risk
        return True

    def open_risk(self) -> float:
        return sum(r for i, r in self.risk.items() if self.state[i] != "RELEASED")

    def _move(self, intent_id: str, allowed: set[str], target: str) -> bool:
        if self.faults.fire("ledger_lock_busy") or self.state.get(intent_id) not in allowed:
            return False
        self.state[intent_id] = target
        return True

    def mark_submitted(self, i: str) -> bool:
        return not self.halted and self._move(i, {"RESERVED"}, "SUBMITTED")

    def mark_unknown(self, i: str, position_id: int = 0) -> bool:
        ok = self._move(i, {"SUBMITTED", "UNKNOWN", "VISIBLE", "CLOSING"}, "UNKNOWN")
        if ok and position_id:
            self.position_id[i] = position_id
        return ok

    def mark_visible(self, i: str, position_id: int) -> bool:
        ok = self._move(i, {"SUBMITTED", "UNKNOWN"}, "VISIBLE")
        if ok:
            self.position_id[i] = position_id
        return ok

    def release_presend(self, i: str) -> bool:
        ok = not self.faults.fire("release_fail") and self._move(i, {"RESERVED"}, "RELEASED")
        if ok:
            self.presend_released.add(i)
        return ok

    def release_rejection(self, i: str) -> bool:
        return not self.faults.fire("release_fail") and self._move(i, {"SUBMITTED"}, "RELEASED")

    def release_no_fill(self, i: str, broker: "Broker", ticket: int) -> bool:
        if self.faults.fire("release_fail"):
            return False
        if broker.history.get(ticket) not in {"CANCELED", "EXPIRED", "REJECTED"} or \
           ticket in broker.active or broker.deals_for(ticket) or broker.positions:
            return False
        return self._move(i, {"SUBMITTED", "UNKNOWN"}, "RELEASED")

    def release_after_flat(self, i: str, broker: "Broker", position_id: int) -> bool:
        if self.faults.fire("release_fail") or self.position_id.get(i) != position_id:
            return False
        if position_id in broker.positions or position_id not in broker.closed_positions:
            return False
        return self._move(i, {"VISIBLE", "CLOSING", "UNKNOWN"}, "RELEASED")

    def halt(self, reason: str) -> None:
        self.halted = True  # latched locally even if persistence fails (as in MQL)
        self.halt_stored = self.halt_stored or not self.faults.fire("halt_store_fail")
        self.halt_reasons.append(reason)


@dataclass
class Broker:
    """Scripted broker evidence. Counts every request the adapter sends."""

    send_outcome: str = "PLACED"  # PLACED | REJECT | TIMEOUT | TIMEOUT_WITH_TICKET
    remove_outcome: str = "DONE"  # DONE | TIMEOUT | REJECT
    order_check_ok: bool = True
    next_ticket: int = 5001
    active: dict[int, dict] = field(default_factory=dict)
    history: dict[int, str] = field(default_factory=dict)
    deals: list[dict] = field(default_factory=list)
    positions: dict[int, dict] = field(default_factory=dict)
    closed_positions: set[int] = field(default_factory=set)
    order_send_calls: int = 0
    remove_calls: int = 0
    history_available: bool = True
    manual_foreign_order: bool = False

    def order_send(self, volume: float) -> tuple[bool, int, str]:
        self.order_send_calls += 1
        if self.send_outcome == "REJECT":
            return True, 0, "REJECT"
        ticket = self.next_ticket
        if self.send_outcome in {"PLACED", "TIMEOUT_WITH_TICKET", "TIMEOUT_SILENT_PLACED"}:
            self.active[ticket] = {"type": "STOP_LIMIT", "current": volume, "initial": volume}
        if self.send_outcome == "PLACED":
            return True, ticket, "PLACED"
        if self.send_outcome == "TIMEOUT_WITH_TICKET":
            return False, ticket, "TIMEOUT"
        return False, 0, "TIMEOUT"

    def remove(self, ticket: int) -> tuple[bool, str]:
        self.remove_calls += 1
        if self.remove_outcome == "DONE":
            return True, "DONE"
        return False, self.remove_outcome

    # broker-side events driven by tests
    def activate(self, ticket: int) -> None:
        self.active[ticket]["type"] = "LIMIT"

    def fill(self, ticket: int, volume: float, position_id: int = 9001, deal: int | None = None) -> None:
        order = self.active[ticket]
        self.deals.append({"deal": deal or (7000 + len(self.deals)), "order": ticket,
                           "volume": volume, "position": position_id})
        order["current"] = round(order["current"] - volume, 8)
        pos = self.positions.setdefault(position_id, {"volume": 0.0, "sl_ok": True})
        pos["volume"] = round(pos["volume"] + volume, 8)
        if order["current"] <= EPS:
            del self.active[ticket]
            self.history[ticket] = "FILLED"

    def terminate(self, ticket: int, state: str) -> None:
        self.active.pop(ticket, None)
        self.history[ticket] = state

    def close_position(self, position_id: int) -> None:
        self.positions.pop(position_id)
        self.closed_positions.add(position_id)

    def deals_for(self, ticket: int) -> list[dict]:
        seen: dict[int, dict] = {}
        for d in self.deals:
            if d["order"] == ticket:
                seen[d["deal"]] = d  # duplicate history rows collapse by deal ticket
        return list(seen.values())


@dataclass
class Report:
    ok: bool
    state: str
    note: str = ""


class Adapter:
    """Mirror of CSTR1PendingStopLimitAdapter (hardened). Stateless across restarts."""

    def __init__(self, journal: Journal, ledger: Ledger, broker: Broker,
                 policy_id: str = "POLICY_A", account_ok: bool = True) -> None:
        self.j, self.l, self.b = journal, ledger, broker
        self.policy_id = policy_id
        self.account_ok = account_ok

    def _latch(self, i: str, reason: str, position_id: int = 0) -> None:
        self.l.mark_unknown(i, position_id)
        self.l.halt(reason)

    # ---------------- submission ----------------
    def submit_once(self, i: str, volume: float, risk: float) -> Report:
        # PersistenceReadyForSubmission: an uncertain PREPARED record blocks every order.
        if any(r.state == "PREPARED" and self.l.state.get(k) != "RELEASED" for k, r in self.j.rows.items()):
            self.l.halt("PREPARED_OUTCOME_UNCERTAIN")
            return Report(False, "MANUAL_INTERVENTION", "NO_ORDER_SENT_PERSISTENCE_BLOCKED")
        if not self.l.reserve(i, risk):
            return Report(False, "REJECTED", "RISK_DENIED_OR_HALTED")
        if not self.j.store_prepared(i, volume, self.policy_id):
            self.l.halt("PENDING_JOURNAL_PREPARE_FAILED")
            return Report(False, "MANUAL_INTERVENTION", "NO_ORDER_SENT_PENDING_JOURNAL_NOT_DURABLE")
        if not self.b.order_check_ok:
            if not self.l.release_presend(i):
                self._latch(i, "PENDING_ORDERCHECK_RELEASE_FAILED")
                return Report(False, "MANUAL_INTERVENTION", "KEEP_PREPARED_RECORD")
            if not self.j.update(i, "ABORTED"):
                self._latch(i, "PENDING_ORDERCHECK_ABORT_JOURNAL_WRITE_FAILED")
                return Report(False, "MANUAL_INTERVENTION", "JOURNAL_REQUIRES_OPERATOR")
            return Report(False, "REJECTED", "ORDERCHECK_FAILED_NO_ORDER_SENT_RESERVATION_RELEASED")
        if not self.l.mark_submitted(i):
            self.l.halt("PENDING_MARK_SUBMITTED_FAILED")
            return Report(False, "MANUAL_INTERVENTION", "NO_ORDER_SENT_MARK_SUBMITTED_FAILED")
        if not self.j.update(i, "SENDING"):
            self._latch(i, "PENDING_JOURNAL_SENDING_WRITE_FAILED")
            return Report(False, "MANUAL_INTERVENTION", "NO_ORDER_SENT_JOURNAL_SENDING_WRITE_FAILED")
        if self.l.faults.fire("crash_after_sending"):
            raise SystemExit("process killed in the send window")
        api_ok, ticket, code = self.b.order_send(volume)
        if api_ok and ticket > 0 and code == "PLACED":
            if not self.j.update(i, "ACKNOWLEDGED", ticket):
                self._latch(i, "PENDING_JOURNAL_ACKNOWLEDGEMENT_WRITE_FAILED")
                return Report(False, "UNKNOWN", "BROKER_ORDER_TICKET_RETURNED_BUT_JOURNAL_ACK_WRITE_FAILED")
            return Report(True, "SUBMITTED", "PENDING_ORDER_ACKNOWLEDGED")
        if api_ok and ticket == 0 and code == "REJECT":
            released = self.l.release_rejection(i)
            recorded = self.j.update(i, "REJECTED_NO_FILL" if released else "UNKNOWN_HALTED")
            if not released or not recorded:
                self._latch(i, "PENDING_DEFINITIVE_REJECTION_RELEASE_FAILED")
                return Report(False, "MANUAL_INTERVENTION", "DEFINITIVE_REJECTION_BUT_NOT_RELEASED")
            return Report(False, "REJECTED", "DEFINITIVE_PENDING_REJECTION_NO_ORDER_OR_DEAL")
        self._latch(i, "PENDING_ORDER_SEND_OUTCOME_UNKNOWN")
        self.j.update(i, "UNKNOWN_HALTED", ticket)
        return Report(False, "UNKNOWN", "ORDER_SEND_OUTCOME_UNKNOWN_KEEP_RESERVATION_NEVER_RESEND")

    # ---------------- operator cancellation ----------------
    def cancel_once(self, i: str) -> Report:
        row = self.j.get(i)
        if row is None or row.order_ticket == 0:
            return Report(False, "MANUAL_INTERVENTION", "PENDING_CANCEL_JOURNAL_RECORD_OR_ORDER_TICKET_NOT_FOUND")
        if row.state not in {"WORKING", "ACTIVATED", "PARTIAL_FILL"}:
            return Report(False, "MANUAL_INTERVENTION", "PENDING_CANCEL_STATE_DOES_NOT_ALLOW_ONE_SHOT_CANCEL")
        if not self.account_ok or row.policy_id != self.policy_id:
            return Report(False, "MANUAL_INTERVENTION", "CANCEL_NOT_SENT_ACCOUNT_OR_POLICY_IDENTITY_MISMATCH")
        if row.order_ticket not in self.b.active:
            return Report(False, "MANUAL_INTERVENTION", "CANCEL_NOT_SENT_TARGET_IDENTITY_UNPROVEN")
        if EPS < row.filled_volume < row.volume - EPS:
            self.l.mark_unknown(i, row.position_id)
            self.l.halt("STOP_LIMIT_PARTIAL_FILL_REMAINDER_CANCEL")
        if not self.j.update(i, "CANCEL_REQUESTED", row.order_ticket, row.filled_volume,
                             row.position_id, row.position_ticket):
            return Report(False, "MANUAL_INTERVENTION", "PENDING_CANCEL_INTENT_NOT_DURABLE")
        ok, code = self.b.remove(row.order_ticket)
        if ok and code == "DONE":
            if not self.j.update(i, "CANCEL_ACKNOWLEDGED", row.order_ticket, row.filled_volume,
                                 row.position_id, row.position_ticket):
                self._latch(i, "PENDING_CANCEL_ACK_JOURNAL_WRITE_FAILED", row.position_id)
                return Report(False, "UNKNOWN", "CANCEL_ACK_NOT_DURABLE")
            return Report(True, "CLOSING", "CANCEL_REQUEST_ACKNOWLEDGED_ORDER_ABSENCE_NOT_YET_CONFIRMED")
        self._latch(i, "PENDING_CANCEL_OUTCOME_UNKNOWN", row.position_id)
        self.j.update(i, "UNKNOWN_HALTED", row.order_ticket, row.filled_volume, row.position_id, row.position_ticket)
        return Report(False, "UNKNOWN", "CANCEL_OUTCOME_UNKNOWN_NO_AUTOMATIC_RETRY_KEEP_RISK_RESERVATION")

    # ---------------- reconciliation (no broker requests) ----------------
    def reconcile(self, i: str) -> Report:
        sends, removes = self.b.order_send_calls, self.b.remove_calls
        try:
            return self._reconcile(i)
        finally:
            assert (self.b.order_send_calls, self.b.remove_calls) == (sends, removes), \
                "reconciliation must never send a broker request"

    def _reconcile(self, i: str) -> Report:
        try:
            row = self.j.get(i)
        except IOError as exc:
            return Report(False, "MANUAL_INTERVENTION", str(exc))
        if row is None:
            return Report(False, "MANUAL_INTERVENTION", "RECORD_NOT_FOUND")
        if row.state in TERMINAL:
            return Report(True, "TERMINAL", "PENDING_RECORD_TERMINAL_NO_NEW_BROKER_ACTION")
        if row.policy_id != self.policy_id:
            self._latch(i, "PENDING_RECONCILIATION_POLICY_MISMATCH", row.position_id)
            return Report(False, "MANUAL_INTERVENTION", "POLICY_ID_CHANGED")
        if row.state == "PREPARED":
            # Never releases. Only the journal row of an already committed release is completed.
            if i not in self.l.presend_released or self.b.active or self.b.positions:
                self._latch(i, "PREPARED_OUTCOME_UNCERTAIN")
                return Report(False, "MANUAL_INTERVENTION", "PREPARED_OUTCOME_UNCERTAIN_NOTHING_RELEASED")
            if not self.j.update(i, "ABORTED"):
                self._latch(i, "PENDING_PREPARED_RECOVERY_ABORT_JOURNAL_FAILED")
                return Report(False, "MANUAL_INTERVENTION", "PREPARED_RECORD_RETAINED_AFTER_RELEASE")
            return Report(True, "REJECTED", "CRASH_RECOVERY_ABORTED_PREPARED_REQUEST_BEFORE_SEND")
        if row.state == "PROTECTED":
            if not self.account_ok:
                return Report(False, "MANUAL_INTERVENTION", "PENDING_ACCOUNT_IDENTITY_DOES_NOT_MATCH_POLICY")
            if row.position_id in self.b.positions:
                return Report(True, "POSITION_VISIBLE", "POSITION_REMAINS_VISIBLE_WITH_DURABLE_RISK_RESERVATION")
            if not self.l.release_after_flat(i, self.b, row.position_id):
                self._latch(i, "PROTECTED_POSITION_MISSING_WITHOUT_RECONCILED_CLOSE", row.position_id)
                return Report(False, "UNKNOWN", "FLAT_HISTORY_UNCONFIRMED")
            if not self.j.update(i, "CLOSED_CONFIRMED", row.order_ticket, row.filled_volume,
                                 row.position_id, row.position_ticket):
                return Report(False, "MANUAL_INTERVENTION", "CLOSE_NOT_DURABLE")
            return Report(True, "FLAT_RECONCILED", "POSITION_FLAT_AND_EXIT_HISTORY_CONFIRMED")
        if row.state == "SENDING":
            self._latch(i, "PENDING_RESTART_WHILE_SENDING_OUTCOME_UNKNOWN")
            if not self.j.update(i, "UNKNOWN_HALTED"):
                return Report(False, "UNKNOWN", "PENDING_SENDING_RECOVERY_JOURNAL_WRITE_FAILED")
            row = self.j.get(i)
        if not self.b.history_available:
            self._latch(i, "PENDING_HISTORY_UNAVAILABLE", row.position_id)
            return Report(False, "UNKNOWN", "PENDING_HISTORY_SELECT_FAILED")
        if self.b.manual_foreign_order:
            self._latch(i, "PENDING_ACTIVE_ORDER_IDENTITY_UNCERTAIN", row.position_id)
            return Report(False, "UNKNOWN", "PENDING_ACTIVE_ORDER_COLLISION")

        ticket = row.order_ticket
        if ticket == 0:  # recovery by unique comment correlation
            candidates = [t for t in self.b.active] + [t for t in self.b.history]
            ticket = candidates[0] if len(candidates) == 1 else 0
        if ticket == 0:
            self._latch(i, "PENDING_ORDER_TICKET_NOT_RECOVERABLE")
            self.j.update(i, "UNKNOWN_HALTED")
            return Report(False, "UNKNOWN", "PENDING_ORDER_NOT_FOUND_IN_ACTIVE_OR_HISTORY_BOOK")

        deals = self.b.deals_for(ticket)
        positions = {d["position"] for d in deals}
        if len(positions) > 1:
            self._latch(i, "PENDING_ENTRY_DEAL_RECONCILIATION_FAILED")
            self.j.update(i, "UNKNOWN_HALTED", ticket, row.filled_volume, row.position_id, row.position_ticket)
            return Report(False, "UNKNOWN", "PENDING_DEALS_HAVE_MULTIPLE_POSITION_IDENTIFIERS")
        filled = round(sum(d["volume"] for d in deals), 8)
        position_id = next(iter(positions), 0)
        if row.position_id and position_id and row.position_id != position_id:
            self._latch(i, "PENDING_POSITION_IDENTIFIER_CHANGED", row.position_id)
            return Report(False, "UNKNOWN", "PENDING_POSITION_IDENTIFIER_CHANGED")

        if ticket in self.b.active:
            order = self.b.active[ticket]
            if abs(order["current"] + filled - row.volume) > EPS:
                self._latch(i, "PENDING_ACTIVE_REMAINDER_VOLUME_MISMATCH", position_id)
                return Report(False, "UNKNOWN", "VOLUME_MISMATCH")
            if EPS < filled < row.volume - EPS:
                self.l.mark_unknown(i, position_id)
                self.l.halt("STOP_LIMIT_PARTIAL_FILL_REQUIRES_RECONCILIATION")
                if row.state not in {"PARTIAL_FILL", "CANCEL_REQUESTED", "CANCEL_ACKNOWLEDGED"}:
                    if not self.j.update(i, "PARTIAL_FILL", ticket, filled, position_id, 0):
                        return Report(False, "MANUAL_INTERVENTION", "PARTIAL_FILL_NOT_DURABLE")
                note = ("PARTIAL_FILL_CANCELLATION_ALREADY_REQUESTED_AWAIT_TERMINAL_ORDER_STATE"
                        if row.state in {"CANCEL_REQUESTED", "CANCEL_ACKNOWLEDGED"} else
                        "PARTIAL_FILL_REMAINDER_ACTIVE_OPERATOR_CANCEL_REQUIRED_KEEP_FULL_RISK_RESERVATION")
                return Report(False, "PARTIAL", note)
            if row.state in {"CANCEL_REQUESTED", "CANCEL_ACKNOWLEDGED"}:
                return Report(False, "CLOSING", "CANCEL_IN_PROGRESS_ACTIVE_ORDER_STILL_VISIBLE_NO_RETRY")
            working = "ACTIVATED" if order["type"] == "LIMIT" else "WORKING"
            if row.state != working and not self.j.update(i, working, ticket, filled):
                self._latch(i, "PENDING_WORKING_STATE_JOURNAL_UPDATE_FAILED")
                return Report(False, "UNKNOWN", "WORKING_STATE_NOT_DURABLE")
            return Report(True, "SUBMITTED", "STOP_LIMIT_PENDING_ORDER_ACTIVE")

        history_state = self.b.history.get(ticket)
        if history_state is None:
            self._latch(i, "PENDING_TERMINAL_ORDER_RECONCILIATION_FAILED", position_id)
            return Report(False, "UNKNOWN", "PENDING_HISTORY_ORDER_IDENTITY_MISMATCH")
        if filled <= EPS:
            if history_state not in {"CANCELED", "EXPIRED", "REJECTED"}:
                self._latch(i, "PENDING_NO_FILL_WITHOUT_TERMINAL_BROKER_STATE")
                return Report(False, "UNKNOWN", "NO_TERMINAL_PROOF")
            if not self.l.release_no_fill(i, self.b, ticket):
                self._latch(i, "PENDING_TERMINAL_NO_FILL_RISK_RELEASE_FAILED")
                return Report(False, "MANUAL_INTERVENTION", "RELEASE_FAILED_KEEP_RESERVATION")
            terminal = "REJECTED_NO_FILL" if history_state == "REJECTED" else "CANCELLED_NO_FILL"
            if not self.j.update(i, terminal, ticket, 0.0):
                return Report(False, "MANUAL_INTERVENTION", "TERMINAL_NOT_DURABLE")
            return Report(True, "REJECTED", "BROKER_TERMINAL_ORDER_CONFIRMED_NO_DEALS_RISK_RESERVATION_RELEASED")
        partial = filled < row.volume - EPS
        if partial:
            self.l.mark_unknown(i, position_id)
            self.l.halt("STOP_LIMIT_PARTIAL_FILL_REQUIRES_RECONCILIATION")
        elif history_state != "FILLED":
            self._latch(i, "PENDING_FULL_FILL_ORDER_STATE_CONFLICT", position_id)
            return Report(False, "UNKNOWN", "FULL_VOLUME_FILL_WITH_NONFILLED_TERMINAL_ORDER_STATE")
        fill_state = "PARTIAL_FILL" if partial else "FILLED_UNPROTECTED"
        if row.state != fill_state and not self.j.update(i, fill_state, ticket, filled, position_id, 0):
            self._latch(i, "PENDING_FILL_STATE_JOURNAL_WRITE_FAILED", position_id)
            return Report(False, "MANUAL_INTERVENTION", "FILL_STATE_NOT_DURABLE")
        if position_id not in self.b.positions:
            self.l.mark_unknown(i, position_id)
            if not self.l.release_after_flat(i, self.b, position_id):
                self._latch(i, "PENDING_POSITION_NOT_VISIBLE_OR_FLAT_HISTORY_UNCONFIRMED", position_id)
                return Report(False, "UNKNOWN", "FLAT_HISTORY_UNCONFIRMED")
            self.j.update(i, "CLOSED_CONFIRMED", ticket, filled, position_id, 0)
            return Report(True, "FLAT_RECONCILED", "ENTRY_AND_EXIT_HISTORY_RECONCILED_POSITION_ALREADY_FLAT")
        pos = self.b.positions[position_id]
        if abs(pos["volume"] - filled) > EPS or not pos["sl_ok"]:
            self._latch(i, "PENDING_POST_FILL_SERVER_PROTECTION_FAILED", position_id)
            return Report(False, "MANUAL_INTERVENTION", "PENDING_LIVE_POSITION_VOLUME_ENTRY_OR_SERVER_SLTP_MISMATCH")
        if not self.l.mark_visible(i, position_id):
            self._latch(i, "PENDING_BROKER_VISIBLE_RESERVATION_WRITE_FAILED", position_id)
            return Report(False, "MANUAL_INTERVENTION", "VISIBLE_NOT_DURABLE")
        if not self.j.update(i, "PROTECTED", ticket, filled, position_id, 100 + position_id):
            self._latch(i, "PENDING_PROTECTED_JOURNAL_WRITE_FAILED", position_id)
            return Report(False, "MANUAL_INTERVENTION", "PROTECTED_NOT_DURABLE")
        return Report(True, "POSITION_VISIBLE", "PARTIAL_FILL_REMAINDER_TERMINAL_POSITION_PROTECTED"
                      if partial else "FULL_FILL_POSITION_AND_SERVER_SLTP_VERIFIED")
