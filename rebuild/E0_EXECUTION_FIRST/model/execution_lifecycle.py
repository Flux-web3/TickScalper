"""Small executable model of the E0 broker-confirmed order lifecycle.

This model is a specification oracle for deterministic unit tests. It is not an
MT5 connector and does not claim broker execution.
"""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum
from math import isfinite


class State(str, Enum):
    FLAT = "FLAT"
    AWAITING_DEAL = "AWAITING_DEAL"
    WORKING = "WORKING"
    PARTIAL_FILL = "PARTIAL_FILL"
    FILLED_UNPROTECTED = "FILLED_UNPROTECTED"
    OPEN_PROTECTED = "OPEN_PROTECTED"
    CLOSED_CONFIRMED = "CLOSED_CONFIRMED"
    NO_FILL_CONFIRMED = "NO_FILL_CONFIRMED"
    UNKNOWN_HALTED = "UNKNOWN_HALTED"


@dataclass(frozen=True)
class Event:
    event_id: str
    kind: str
    data: dict


@dataclass
class ExecutionLifecycle:
    requested_volume: float
    max_adverse_points: float = 5.0
    max_risk_fraction: float = 0.02
    state: State = State.FLAT
    halt_reason: str = ""
    order_ticket: int | None = None
    requested_risk: float = 0.0
    balance: float = 0.0
    reference_price: float = 0.0
    adverse_points: float = 0.0
    filled_volume: float = 0.0
    exit_volume: float = 0.0
    position_id: int | None = None
    server_sl: float = 0.0
    seen_event_ids: set[str] = field(default_factory=set)
    seen_deal_tickets: set[int] = field(default_factory=set)
    orphan_deals: list[dict] = field(default_factory=list)
    intent_recorded: bool = False

    @property
    def can_submit(self) -> bool:
        return self.state == State.FLAT and not self.halt_reason and not self.intent_recorded

    def _halt(self, reason: str) -> None:
        self.state = State.UNKNOWN_HALTED
        if not self.halt_reason:
            self.halt_reason = reason

    def apply(self, event: Event) -> State:
        """Apply an event idempotently. Unknown/conflicting evidence fails closed."""
        if not event.event_id or event.event_id in self.seen_event_ids:
            return self.state
        self.seen_event_ids.add(event.event_id)
        d = event.data

        if event.kind == "intent_recorded":
            if not self.can_submit:
                self._halt("DUPLICATE_OR_INVALID_INTENT")
            else:
                volume = float(d.get("volume", 0.0))
                if not isfinite(volume) or volume <= 0 or abs(volume - self.requested_volume) > 1e-9:
                    self._halt("INTENT_VOLUME_MISMATCH")
                else:
                    self.intent_recorded = True
                    self.reference_price = float(d.get("reference_price", 0.0))
                    self.balance = float(d.get("balance", 0.0))
                    self.requested_risk = float(d.get("estimated_risk", 0.0))
                    if self.balance <= 0 or self.requested_risk < 0 or not isfinite(self.requested_risk):
                        self._halt("INVALID_RISK_EVIDENCE")
                    elif self.requested_risk > self.balance * self.max_risk_fraction:
                        self._halt("PER_TRADE_RISK_LIMIT")
        elif event.kind == "send_result":
            if not self.intent_recorded:
                self._halt("SEND_WITHOUT_DURABLE_INTENT")
            elif not d.get("call_ok", False):
                self._halt("SEND_OUTCOME_UNKNOWN")
            else:
                order = int(d.get("order_ticket", 0) or 0)
                if order > 0:
                    self.order_ticket = order
                # A successful call/retcode is an acknowledgement only.
                if self.halt_reason:
                    self.state = State.UNKNOWN_HALTED
                else:
                    self.state = State.AWAITING_DEAL
                for orphan in list(self.orphan_deals):
                    if int(orphan.get("order_ticket", 0)) == self.order_ticket:
                        self._apply_deal(orphan)
                        self.orphan_deals.remove(orphan)
        elif event.kind == "order_active":
            order = int(d.get("order_ticket", 0) or 0)
            if self.order_ticket is not None and order != self.order_ticket:
                return self.state
            self.order_ticket = order or self.order_ticket
            if self.order_ticket and not self.halt_reason:
                self.state = State.WORKING
        elif event.kind == "deal_add":
            order = int(d.get("order_ticket", 0) or 0)
            if self.order_ticket is None:
                self.orphan_deals.append(d.copy())
                # A deal is real evidence, but it is not attributed until its order is correlated.
                if not self.halt_reason:
                    self.state = State.AWAITING_DEAL
            elif order != self.order_ticket:
                return self.state
            else:
                self._apply_deal(d)
        elif event.kind == "order_terminal":
            order = int(d.get("order_ticket", 0) or 0)
            if self.order_ticket is not None and order != self.order_ticket:
                return self.state
            terminal = str(d.get("status", "")).upper()
            if self.filled_volume > self.requested_volume + 1e-9:
                self._halt("OVERFILL")
            elif self.filled_volume > 1e-9 and self.filled_volume < self.requested_volume - 1e-9:
                self._halt("PARTIAL_FILL_REQUIRES_RECONCILIATION")
            elif self.filled_volume <= 1e-9 and terminal in {"CANCELLED", "REJECTED", "EXPIRED"}:
                self.state = State.NO_FILL_CONFIRMED
            elif self.filled_volume + 1e-9 >= self.requested_volume:
                self.state = State.FILLED_UNPROTECTED
            else:
                self._halt("ORDER_TERMINAL_WITHOUT_PROOF")
        elif event.kind == "position_snapshot":
            exists = bool(d.get("exists", False))
            if self.filled_volume <= 1e-9:
                return self.state
            if exists:
                position_volume = float(d.get("volume", 0.0))
                if abs(position_volume - self.filled_volume) > float(d.get("volume_tolerance", 1e-8)):
                    self._halt("POSITION_VOLUME_MISMATCH")
                elif float(d.get("sl", 0.0)) <= 0:
                    self._halt("SERVER_STOP_MISSING")
                else:
                    self.position_id = int(d.get("position_id", 0) or 0) or self.position_id
                    self.server_sl = float(d["sl"])
                    self.state = State.OPEN_PROTECTED
            elif d.get("closed_history_confirmed", False):
                if self.exit_volume + 1e-9 < self.filled_volume:
                    self._halt("EXIT_VOLUME_MISMATCH")
                else:
                    self.state = State.CLOSED_CONFIRMED
            else:
                self._halt("POSITION_MISSING_WITHOUT_EXIT_HISTORY")
        elif event.kind == "exit_deal":
            ticket = int(d.get("deal_ticket", 0) or 0)
            volume = float(d.get("volume", 0.0))
            if ticket <= 0 or not isfinite(volume) or volume <= 0:
                self._halt("INVALID_EXIT_DEAL")
            elif ticket not in self.seen_deal_tickets:
                self.seen_deal_tickets.add(ticket)
                self.exit_volume += volume
        elif event.kind == "deviation_check":
            value = float(d.get("adverse_points", 0.0))
            if not isfinite(value) or value < 0:
                self._halt("INVALID_DEVIATION_EVIDENCE")
            elif value > self.max_adverse_points:
                self._halt("POST_FILL_ADVERSE_DEVIATION")
            else:
                self.adverse_points = max(self.adverse_points, value)
        elif event.kind == "risk_check":
            risk = float(d.get("risk", 0.0))
            balance = float(d.get("balance", 0.0))
            if not isfinite(risk) or not isfinite(balance) or balance <= 0 or risk < 0:
                self._halt("INVALID_RISK_EVIDENCE")
            elif risk > balance * self.max_risk_fraction:
                self._halt("POST_FILL_RISK_OVERRUN")
        else:
            self._halt("UNKNOWN_EVENT_KIND")

        return self.state

    def _apply_deal(self, data: dict) -> None:
        ticket = int(data.get("deal_ticket", 0) or 0)
        if ticket <= 0:
            self._halt("DEAL_WITHOUT_TICKET")
            return
        if ticket in self.seen_deal_tickets:
            return
        self.seen_deal_tickets.add(ticket)
        entry = str(data.get("entry", "IN")).upper()
        volume = float(data.get("volume", 0.0))
        if not isfinite(volume) or volume <= 0:
            self._halt("INVALID_DEAL_VOLUME")
            return
        if entry in {"IN", "INOUT"}:
            self.filled_volume += volume
            self.position_id = int(data.get("position_id", 0) or 0) or self.position_id
            if self.filled_volume > self.requested_volume + 1e-9:
                self._halt("OVERFILL")
            elif self.filled_volume < self.requested_volume - 1e-9:
                self.state = State.PARTIAL_FILL
            else:
                self.state = State.FILLED_UNPROTECTED
        elif entry in {"OUT", "OUT_BY"}:
            self.exit_volume += volume
        else:
            self._halt("UNKNOWN_DEAL_ENTRY")
