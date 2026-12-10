from __future__ import annotations

import json
import math
import re
from dataclasses import dataclass
from datetime import datetime, timedelta
from pathlib import Path


@dataclass(frozen=True, slots=True)
class CostModel:
    broker: str
    server: str
    symbol: str
    account_currency: str
    execution_price_mode: str
    tick_size: float
    tick_value_per_lot: float
    commission_per_lot_per_side: float
    other_fees_per_lot_per_side: float
    slippage_ticks_per_side: float
    swap_long_per_lot_per_day: float
    swap_short_per_lot_per_day: float
    captured_at_utc: str
    source_evidence_sha256: str

    def __post_init__(self) -> None:
        for field in (
            "broker",
            "server",
            "symbol",
            "account_currency",
            "captured_at_utc",
            "source_evidence_sha256",
        ):
            value = getattr(self, field)
            if not isinstance(value, str) or not value.strip():
                raise ValueError(f"{field} is required")
        if not isinstance(self.execution_price_mode, str) or self.execution_price_mode != "bid_ask":
            raise ValueError("execution_price_mode must be bid_ask")
        for field in (
            "tick_size",
            "tick_value_per_lot",
            "commission_per_lot_per_side",
            "other_fees_per_lot_per_side",
            "slippage_ticks_per_side",
            "swap_long_per_lot_per_day",
            "swap_short_per_lot_per_day",
        ):
            value = getattr(self, field)
            if (
                not isinstance(value, (int, float))
                or isinstance(value, bool)
                or not math.isfinite(value)
            ):
                raise ValueError(f"{field} must be a finite number")
        if self.tick_size <= 0 or self.tick_value_per_lot <= 0:
            raise ValueError("tick_size and tick_value_per_lot must be positive")
        for field in (
            "commission_per_lot_per_side",
            "other_fees_per_lot_per_side",
            "slippage_ticks_per_side",
        ):
            if getattr(self, field) < 0:
                raise ValueError(f"{field} must be non-negative")
        if not re.fullmatch(r"[0-9a-f]{64}", self.source_evidence_sha256):
            raise ValueError("source_evidence_sha256 must be lowercase SHA-256")
        try:
            captured = datetime.fromisoformat(self.captured_at_utc.replace("Z", "+00:00"))
        except ValueError as exc:
            raise ValueError("captured_at_utc must be an ISO-8601 timestamp") from exc
        if captured.tzinfo is None or captured.utcoffset() != timedelta(0):
            raise ValueError("captured_at_utc must be expressed in UTC (Z or +00:00)")


_REQUIRED = {
    "broker",
    "server",
    "symbol",
    "account_currency",
    "execution_price_mode",
    "tick_size",
    "tick_value_per_lot",
    "commission_per_lot_per_side",
    "other_fees_per_lot_per_side",
    "slippage_ticks_per_side",
    "swap_long_per_lot_per_day",
    "swap_short_per_lot_per_day",
    "captured_at_utc",
    "source_evidence_sha256",
}


def load_cost_model(path: str | Path) -> CostModel:
    with Path(path).open("r", encoding="utf-8") as handle:
        payload = json.load(handle)
    if not isinstance(payload, dict):
        raise ValueError("cost model must be a JSON object")
    missing = _REQUIRED - payload.keys()
    extra = payload.keys() - _REQUIRED
    if missing:
        raise ValueError("missing cost-model fields: " + ", ".join(sorted(missing)))
    if extra:
        raise ValueError("unknown cost-model fields: " + ", ".join(sorted(extra)))
    try:
        return CostModel(**payload)
    except (TypeError, ValueError) as exc:
        raise ValueError(f"invalid cost model: {exc}") from exc