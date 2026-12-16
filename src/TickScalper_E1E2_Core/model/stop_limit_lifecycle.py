"""Deterministic reference model for the E1 Stop-Limit pending-order lifecycle.

This is a specification oracle for tests, not a MetaTrader connector. It never
submits or cancels a broker order. Ambiguous broker evidence is fail-closed.
"""
from __future__ import annotations

from dataclasses import asdict, dataclass, field
from enum import Enum
from math import isfinite
from typing import Any


class State(str, Enum):
    FLAT = "FLAT"
    PREPARED = "PREPARED"
    SENDING = "SENDING"
    ACKNOWLEDGED = "ACKNOWLEDGED"
    WORKING = "WORKING"
    ACTIVATED = "ACTIVATED"
    CANCEL_REQUESTED = "CANCEL_REQUESTED"
    CANCEL_ACKNOWLEDGED = "CANCEL_ACKNOWLEDGED"
    PARTIAL_FILL = "PARTIAL_FILL"
    FILLED_UNPROTECTED = "FILLED_UNPROTECTED"
    OPEN_PROTECTED = "OPEN_PROTECTED"
    CANCELLED_NO_FILL = "CANCELLED_NO_FILL"
    REJECTED_NO_FILL = "REJECTED_NO_FILL"
    CLOSED_CONFIRMED = "CLOSED_CONFIRMED"
    UNKNOWN_HALTED = "UNKNOWN_HALTED"


@dataclass(frozen=True)
class Event:
    event_id: str
    kind: str
    data: dict[str, Any]


@dataclass
class PendingOrderLifecycle:
    requested_volume: float
    side: str
    limit_price: float
    trigger_price: float
    stop_loss: float
    take_profit: float = 0.0
    expires_at: int = 0
    symbol: str = ""
    magic: int = 0
    max_adverse_points: float = 0.0
    point: float = 0.0
    state: State = State.FLAT
    halt_reason: str = ""
    intent_id: str = ""
    order_ticket: int | None = None
    position_id: int | None = None
    filled_volume: float = 0.0
    exit_volume: float = 0.0
    entry_notional: float = 0.0
    seen_event_ids: set[str] = field(default_factory=set)
    seen_deal_tickets: set[int] = field(default_factory=set)
    orphan_deals: list[dict[str, Any]] = field(default_factory=list)
    submission_attempted: bool = False
    terminal_order_confirmed: bool = False
    active_order_confirmed: bool = False
    cancel_attempted: bool = False
    close_history_confirmed: bool = False

    @property
    def can_submit(self) -> bool:
        return self.state == State.FLAT and not self.halt_reason and not self.submission_attempted

    @property
    def no_fill_release_allowed(self) -> bool:
        return (
            self.state in {State.CANCELLED_NO_FILL, State.REJECTED_NO_FILL}
            and self.terminal_order_confirmed
            and not self.active_order_confirmed
            and self.filled_volume <= 1e-12
            and self.position_id is None
        )

    def _halt(self, reason: str) -> None:
        self.state = State.UNKNOWN_HALTED
        if not self.halt_reason:
            self.halt_reason = reason

    def prepare(self, event: Event) -> State:
        if not event.event_id or event.event_id in self.seen_event_ids:
            return self.state
        self.seen_event_ids.add(event.event_id)
        d = event.data
        if event.kind != "prepare" or not self.can_submit:
            self._halt("DUPLICATE_OR_INVALID_PREPARE")
            return self.state

        required = {
            "intent_id": str,
            "symbol": str,
            "magic": int,
            "side": str,
            "requested_volume": (int, float),
            "trigger_price": (int, float),
            "limit_price": (int, float),
            "stop_loss": (int, float),
            "expires_at": int,
            "now": int,
        }
        for key, expected in required.items():
            value = d.get(key)
            if not isinstance(value, expected):
                self._halt("PREPARE_FIELD_INVALID_" + key.upper())
                return self.state
        numeric = [d["requested_volume"], d["trigger_price"], d["limit_price"], d["stop_loss"]]
        if not all(isfinite(float(value)) for value in numeric):
            self._halt("PREPARE_NONFINITE_PRICE_OR_VOLUME")
            return self.state
        if (
            d["requested_volume"] <= 0
            or d["magic"] <= 0
            or d["expires_at"] <= d["now"]
            or not d["intent_id"]
            or not d["symbol"]
            or d["side"] not in {"BUY", "SELL"}
        ):
            self._halt("PREPARE_ID_VOLUME_OR_EXPIRY_INVALID")
            return self.state
        if d["side"] == "BUY":
            valid_geometry = d["trigger_price"] > d["limit_price"] >= d.get("current_ask", d["limit_price"])
            valid_stops = 0 < d["stop_loss"] < d["limit_price"]
            valid_tp = d.get("take_profit", 0.0) == 0.0 or d["take_profit"] > d["limit_price"]
        else:
            valid_geometry = d["trigger_price"] < d["limit_price"] <= d.get("current_bid", d["limit_price"])
            valid_stops = d["stop_loss"] > d["limit_price"]
            valid_tp = d.get("take_profit", 0.0) == 0.0 or 0 < d["take_profit"] < d["limit_price"]
        if not valid_geometry or not valid_stops or not valid_tp:
            self._halt("STOP_LIMIT_PRICE_GEOMETRY_INVALID")
            return self.state

        self.intent_id = d["intent_id"]
        self.symbol = d["symbol"]
        self.magic = int(d["magic"])
        self.side = d["side"]
        self.requested_volume = float(d["requested_volume"])
        self.trigger_price = float(d["trigger_price"])
        self.limit_price = float(d["limit_price"])
        self.stop_loss = float(d["stop_loss"])
        self.take_profit = float(d.get("take_profit", 0.0))
        self.expires_at = int(d["expires_at"])
        self.point = float(d.get("point", 0.0))
        self.max_adverse_points = float(d.get("max_adverse_points", 0.0))
        self.state = State.PREPARED
        return self.state

    def apply(self, event: Event) -> State:
        """Apply out-of-order broker evidence idempotently and fail-closed."""
        if not event.event_id or event.event_id in self.seen_event_ids:
            return self.state
        self.seen_event_ids.add(event.event_id)
        d = event.data

        if event.kind == "send_started":
            if self.state != State.PREPARED or self.submission_attempted:
                self._halt("SEND_WITHOUT_SINGLE_PREPARE")
            else:
                self.submission_attempted = True
                self.state = State.SENDING

        elif event.kind == "send_result":
            if self.state not in {State.SENDING, State.UNKNOWN_HALTED}:
                self._halt("SEND_RESULT_WITHOUT_DURABLE_SENDING_STATE")
            else:
                ticket = int(d.get("order_ticket", 0) or 0)
                retcode = int(d.get("retcode", 0) or 0)
                if d.get("call_ok") and ticket > 0 and retcode in {10008, 10009}:
                    if self.order_ticket not in (None, ticket):
                        self._halt("BROKER_ORDER_TICKET_CHANGED")
                    else:
                        self.order_ticket = ticket
                        self.state = State.ACKNOWLEDGED if not self.halt_reason else State.UNKNOWN_HALTED
                        self._replay_orphan_deals()
                elif d.get("call_ok") and ticket == 0 and retcode in set(d.get("definitive_rejections", [])):
                    self.state = State.REJECTED_NO_FILL
                    self.terminal_order_confirmed = True
                else:
                    self._halt("SEND_OUTCOME_UNKNOWN_NO_AUTOMATIC_RETRY")

        elif event.kind == "order_snapshot":
            if not self._identity_matches(d):
                self._halt("BROKER_ORDER_IDENTITY_OR_PRICE_MISMATCH")
            else:
                status = str(d.get("status", "")).upper()
                order_type = str(d.get("order_type", "")).upper()
                ticket = int(d.get("order_ticket", 0) or 0)
                if self.order_ticket is None and ticket > 0 and d.get("unique_correlation", False):
                    self.order_ticket = ticket
                if self.order_ticket is None or ticket != self.order_ticket:
                    self._halt("ORDER_SNAPSHOT_NOT_CORRELATED")
                elif status in {"PLACED", "PARTIAL"} and d.get("active", True):
                    self.active_order_confirmed = True
                    self.terminal_order_confirmed = False
                    expected_stop = "BUY_STOP_LIMIT" if self.side == "BUY" else "SELL_STOP_LIMIT"
                    expected_limit = "BUY_LIMIT" if self.side == "BUY" else "SELL_LIMIT"
                    if order_type == expected_stop:
                        self.state = State.WORKING if not self.halt_reason else State.UNKNOWN_HALTED
                    elif order_type == expected_limit:
                        self.state = State.ACTIVATED if not self.halt_reason else State.UNKNOWN_HALTED
                    else:
                        self._halt("UNEXPECTED_ACTIVE_ORDER_TYPE")
                elif status in {"CANCELLED", "EXPIRED", "REJECTED", "FILLED"} and not d.get("active", False):
                    self.active_order_confirmed = False
                    self.terminal_order_confirmed = True
                    self._apply_terminal_order(status)
                else:
                    self._halt("ORDER_STATE_UNRECOGNIZED_OR_CONTRADICTORY")

        elif event.kind == "activation":
            ticket = int(d.get("order_ticket", 0) or 0)
            if ticket != self.order_ticket or not d.get("active_limit_order", False):
                self._halt("STOP_LIMIT_ACTIVATION_NOT_CONFIRMED")
            elif not self.halt_reason:
                self.state = State.ACTIVATED
                self.active_order_confirmed = True

        elif event.kind == "deal_add":
            ticket = int(d.get("order_ticket", 0) or 0)
            if self.order_ticket is None:
                self.orphan_deals.append(d.copy())
                self.state = State.UNKNOWN_HALTED
                if not self.halt_reason:
                    self.halt_reason = "DEAL_ARRIVED_BEFORE_ORDER_TICKET_CORRELATION"
            elif ticket != self.order_ticket:
                # A deal from another order must not be attached to this intent.
                return self.state
            else:
                self._apply_entry_deal(d)

        elif event.kind == "cancel_request":
            if self.order_ticket is None or self.state not in {
                State.WORKING, State.ACTIVATED, State.PARTIAL_FILL, State.UNKNOWN_HALTED
            }:
                self._halt("CANCEL_REQUEST_WITHOUT_CORRELATED_WORKING_ORDER")
            elif self.cancel_attempted:
                self._halt("DUPLICATE_CANCEL_ATTEMPT_BLOCKED")
            else:
                self.cancel_attempted = True
                self.state = State.CANCEL_REQUESTED
                if 0 < self.filled_volume < self.requested_volume - 1e-12:
                    self.halt_reason = self.halt_reason or "PARTIAL_FILL_REQUIRES_RECONCILIATION"

        elif event.kind == "cancel_result":
            if self.state != State.CANCEL_REQUESTED:
                self._halt("CANCEL_RESULT_WITHOUT_DURABLE_CANCEL_INTENT")
            elif d.get("call_ok") and int(d.get("retcode", 0)) == 10009:
                self.state = State.CANCEL_ACKNOWLEDGED
                # This is only a request response; terminal order history is required.
            else:
                self._halt("CANCEL_OUTCOME_UNKNOWN_NO_AUTOMATIC_RETRY")

        elif event.kind == "position_snapshot":
            self._apply_position_snapshot(d)

        elif event.kind == "exit_deal":
            ticket = int(d.get("deal_ticket", 0) or 0)
            volume = float(d.get("volume", 0.0) or 0.0)
            if ticket <= 0 or not isfinite(volume) or volume <= 0:
                self._halt("INVALID_EXIT_DEAL")
            elif ticket not in self.seen_deal_tickets:
                self.seen_deal_tickets.add(ticket)
                self.exit_volume += volume

        elif event.kind == "closed_history":
            if (
                d.get("no_live_position", False)
                and d.get("history_reconciled", False)
                and self.filled_volume > 0
                and abs(self.exit_volume - self.filled_volume) <= float(d.get("volume_tolerance", 1e-8))
            ):
                self.close_history_confirmed = True
                self.state = State.CLOSED_CONFIRMED
            else:
                self._halt("CLOSE_HISTORY_NOT_RECONCILED")

        elif event.kind == "recovery_candidates":
            candidates = d.get("candidates", [])
            if self.order_ticket is not None:
                self._halt("RECOVERY_CORRELATION_MUST_NOT_REPLACE_PERSISTED_TICKET")
            elif len(candidates) == 1:
                candidate = candidates[0]
                if self._identity_matches(candidate) and int(candidate.get("order_ticket", 0)) > 0:
                    self.order_ticket = int(candidate["order_ticket"])
                    self.state = State.ACKNOWLEDGED
                    self._replay_orphan_deals()
                else:
                    self._halt("RECOVERY_CANDIDATE_IDENTITY_MISMATCH")
            else:
                self._halt("RECOVERY_ORDER_MISSING_OR_AMBIGUOUS")

        else:
            self._halt("UNKNOWN_EVENT_KIND")

        return self.state

    def _identity_matches(self, data: dict[str, Any]) -> bool:
        if not self.intent_id:
            return False
        required = {
            "symbol": self.symbol,
            "magic": self.magic,
            "volume": self.requested_volume,
            "trigger_price": self.trigger_price,
            "limit_price": self.limit_price,
            "stop_loss": self.stop_loss,
            "expires_at": self.expires_at,
        }
        for key, expected in required.items():
            actual = data.get(key)
            if actual is None:
                return False
            if isinstance(expected, float):
                if not isfinite(float(actual)) or abs(float(actual) - expected) > 1e-9:
                    return False
            elif actual != expected:
                return False
        return True

    def _apply_terminal_order(self, status: str) -> None:
        if self.filled_volume > self.requested_volume + 1e-9:
            self._halt("OVERFILL")
        elif 0 < self.filled_volume < self.requested_volume - 1e-9:
            self._halt("PARTIAL_FILL_REQUIRES_RECONCILIATION")
        elif self.filled_volume + 1e-9 >= self.requested_volume:
            self.state = State.FILLED_UNPROTECTED
        elif status in {"CANCELLED", "EXPIRED"}:
            self.state = State.CANCELLED_NO_FILL
        elif status == "REJECTED":
            self.state = State.REJECTED_NO_FILL
        else:
            self._halt("TERMINAL_ORDER_WITHOUT_DEAL_EVIDENCE")

    def _apply_entry_deal(self, data: dict[str, Any]) -> None:
        ticket = int(data.get("deal_ticket", 0) or 0)
        volume = float(data.get("volume", 0.0) or 0.0)
        price = float(data.get("price", 0.0) or 0.0)
        position = int(data.get("position_id", 0) or 0)
        entry = str(data.get("entry", "IN")).upper()
        if ticket <= 0 or not isfinite(volume) or volume <= 0 or not isfinite(price) or price <= 0:
            self._halt("ENTRY_DEAL_FIELDS_INVALID")
            return
        if ticket in self.seen_deal_tickets:
            return
        if entry not in {"IN", "INOUT"} or position <= 0:
            self._halt("ENTRY_DEAL_DIRECTION_OR_POSITION_ID_INVALID")
            return
        if (self.side == "BUY" and price > self.limit_price + 1e-9) or (
            self.side == "SELL" and price < self.limit_price - 1e-9
        ):
            self._halt("FILL_BREACHED_PROTECTED_LIMIT_PRICE")
            return
        if self.position_id not in (None, position):
            self._halt("DEAL_POSITION_IDENTIFIER_CHANGED")
            return
        self.seen_deal_tickets.add(ticket)
        self.position_id = position
        self.filled_volume += volume
        self.entry_notional += volume * price
        if self.filled_volume > self.requested_volume + 1e-9:
            self._halt("OVERFILL")
        elif self.filled_volume < self.requested_volume - 1e-9:
            self.state = State.PARTIAL_FILL
        else:
            self.state = State.FILLED_UNPROTECTED

    def _replay_orphan_deals(self) -> None:
        if self.order_ticket is None:
            return
        for orphan in list(self.orphan_deals):
            if int(orphan.get("order_ticket", 0) or 0) == self.order_ticket:
                self._apply_entry_deal(orphan)
                self.orphan_deals.remove(orphan)

    def _apply_position_snapshot(self, data: dict[str, Any]) -> None:
        if self.filled_volume <= 1e-12:
            return
        if not data.get("exists", False):
            if data.get("closed_history_confirmed", False):
                self.apply(Event("position-close-reconcile", "closed_history", {
                    "no_live_position": True,
                    "history_reconciled": True,
                    "volume_tolerance": data.get("volume_tolerance", 1e-8),
                }))
            else:
                self._halt("POSITION_MISSING_WITHOUT_EXIT_HISTORY")
            return

        position_id = int(data.get("position_id", 0) or 0)
        magic = int(data.get("magic", 0) or 0)
        symbol = str(data.get("symbol", ""))
        side = str(data.get("side", "")).upper()
        volume = float(data.get("volume", 0.0) or 0.0)
        sl = float(data.get("sl", 0.0) or 0.0)
        tp = float(data.get("tp", 0.0) or 0.0)
        tolerance = float(data.get("volume_tolerance", 1e-8))
        if (
            position_id <= 0
            or position_id != self.position_id
            or magic != self.magic
            or symbol != self.symbol
            or side != self.side
            or not isfinite(volume)
            or abs(volume - self.filled_volume) > tolerance
        ):
            self._halt("POSITION_IDENTITY_OR_VOLUME_MISMATCH")
        elif not isfinite(sl) or abs(sl - self.stop_loss) > 1e-9 or sl <= 0:
            self._halt("SERVER_STOP_MISSING_OR_MISMATCH")
        elif self.take_profit > 0 and (not isfinite(tp) or abs(tp - self.take_profit) > 1e-9):
            self._halt("SERVER_TAKE_PROFIT_MISSING_OR_MISMATCH")
        else:
            self.state = State.OPEN_PROTECTED

    def snapshot(self) -> dict[str, Any]:
        """Return a JSON-compatible snapshot; set-valued dedupe indexes are sorted."""
        result = asdict(self)
        result["state"] = self.state.value
        result["seen_event_ids"] = sorted(self.seen_event_ids)
        result["seen_deal_tickets"] = sorted(self.seen_deal_tickets)
        result["orphan_deals"] = list(self.orphan_deals)
        return result

    @classmethod
    def restore(cls, snapshot: dict[str, Any]) -> "PendingOrderLifecycle":
        values = dict(snapshot)
        values["state"] = State(values["state"])
        values["seen_event_ids"] = set(values.get("seen_event_ids", []))
        values["seen_deal_tickets"] = set(values.get("seen_deal_tickets", []))
        return cls(**values)
