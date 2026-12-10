from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Literal

from .dataset import QuoteTick, validate_tick_order


@dataclass(frozen=True, slots=True)
class STR03Config:
    impulse_lookback_changes: int
    min_impulse_displacement_ticks: float
    min_impulse_persistence: float
    min_pullback_quotes: int
    max_pullback_quotes: int
    min_pullback_depth_fraction: float
    max_pullback_depth_fraction: float
    breakout_buffer_ticks: float
    max_setup_age_ms: int
    max_spread_ticks: float
    max_intertick_gap_ms: int

    def __post_init__(self) -> None:
        for name in (
            "impulse_lookback_changes",
            "min_pullback_quotes",
            "max_pullback_quotes",
            "max_setup_age_ms",
            "max_intertick_gap_ms",
        ):
            value = getattr(self, name)
            if not isinstance(value, int) or isinstance(value, bool):
                raise ValueError(f"{name} must be an integer")
        if self.impulse_lookback_changes < 2:
            raise ValueError("impulse_lookback_changes must be at least two")
        if self.min_pullback_quotes < 1 or self.max_pullback_quotes < self.min_pullback_quotes:
            raise ValueError("invalid pullback quote-count bounds")
        for name in (
            "min_impulse_displacement_ticks",
            "min_impulse_persistence",
            "min_pullback_depth_fraction",
            "max_pullback_depth_fraction",
            "breakout_buffer_ticks",
            "max_spread_ticks",
        ):
            value = getattr(self, name)
            if (
                not isinstance(value, (int, float))
                or isinstance(value, bool)
                or not math.isfinite(value)
            ):
                raise ValueError(f"{name} must be a finite number")
        if (
            self.min_impulse_displacement_ticks <= 0
            or self.breakout_buffer_ticks <= 0
            or self.max_spread_ticks <= 0
        ):
            raise ValueError("displacement, breakout buffer and spread must be positive")
        if not 0 <= self.min_impulse_persistence <= 1:
            raise ValueError("min_impulse_persistence must be within [0, 1]")
        if not (
            0 < self.min_pullback_depth_fraction
            < self.max_pullback_depth_fraction < 1
        ):
            raise ValueError("pullback-depth fractions must satisfy 0 < min < max < 1")
        if self.max_setup_age_ms <= 0 or self.max_intertick_gap_ms <= 0:
            raise ValueError("time limits must be positive")


@dataclass(frozen=True, slots=True)
class STR03Signal:
    time_msc: int
    sequence: int
    direction: Literal["BUY", "SELL"]
    pivot_time_msc: int
    pivot_sequence: int
    reference_mid: float
    impulse_displacement_ticks: float
    pullback_depth_fraction: float
    pullback_quote_count: int
    reason_code: str = "STR03_MICRO_PULLBACK_BREAKOUT"


def evaluate_str03(
    ticks: tuple[QuoteTick, ...] | list[QuoteTick],
    *,
    trade_tick_size: float,
    config: STR03Config,
) -> tuple[STR03Signal, ...]:
    if (
        not isinstance(trade_tick_size, (int, float))
        or isinstance(trade_tick_size, bool)
        or not math.isfinite(trade_tick_size)
        or trade_tick_size <= 0
    ):
        raise ValueError("trade_tick_size must be a finite positive number")
    ordered = validate_tick_order(ticks)
    emitted_pivots: set[tuple[int, int]] = set()
    signals: list[STR03Signal] = []
    epsilon = max(trade_tick_size * 1e-6, 1e-12)

    for current_index in range(config.impulse_lookback_changes + config.min_pullback_quotes + 1, len(ordered)):
        current = ordered[current_index]
        first_pivot = max(
            config.impulse_lookback_changes,
            current_index - config.max_pullback_quotes - 1,
        )
        last_pivot = current_index - config.min_pullback_quotes - 1

        # Most recent valid pivot wins, and a pivot can emit only one candidate.
        for pivot_index in range(last_pivot, first_pivot - 1, -1):
            pivot = ordered[pivot_index]
            pivot_key = (pivot.time_msc, pivot.sequence)
            if pivot_key in emitted_pivots:
                continue

            pullback = ordered[pivot_index + 1 : current_index]
            pullback_count = len(pullback)
            if not config.min_pullback_quotes <= pullback_count <= config.max_pullback_quotes:
                continue
            if current.time_msc - pivot.time_msc > config.max_setup_age_ms:
                continue

            impulse_start = pivot_index - config.impulse_lookback_changes
            impulse_window = ordered[impulse_start : pivot_index + 1]
            setup_window = ordered[impulse_start : current_index + 1]
            impulse_mids = [tick.mid for tick in impulse_window]
            pullback_mids = [tick.mid for tick in pullback]
            changes = [
                impulse_mids[index] - impulse_mids[index - 1]
                for index in range(1, len(impulse_mids))
            ]
            absolute_path = sum(abs(change) for change in changes)
            if absolute_path <= epsilon:
                continue

            displacement = impulse_mids[-1] - impulse_mids[0]
            displacement_ticks = displacement / trade_tick_size
            persistence = abs(displacement) / absolute_path
            if abs(displacement_ticks) < config.min_impulse_displacement_ticks:
                continue
            if persistence + 1e-12 < config.min_impulse_persistence:
                continue

            max_spread_ticks = max(tick.spread for tick in setup_window) / trade_tick_size
            max_gap_ms = max(
                setup_window[index].time_msc - setup_window[index - 1].time_msc
                for index in range(1, len(setup_window))
            )
            if max_spread_ticks > config.max_spread_ticks:
                continue
            if max_gap_ms > config.max_intertick_gap_ms:
                continue

            pivot_mid = pivot.mid
            if displacement > 0:
                # The impulse must end at its local high; the pullback cannot
                # re-break that high before the current continuation quote.
                if any(value > pivot_mid + epsilon for value in impulse_mids[:-1]):
                    continue
                if any(value > pivot_mid + epsilon for value in pullback_mids):
                    continue
                depth_ticks = (pivot_mid - min(pullback_mids)) / trade_tick_size
                confirmed = current.mid >= pivot_mid + config.breakout_buffer_ticks * trade_tick_size - epsilon
                direction: Literal["BUY", "SELL"] = "BUY"
            else:
                if any(value < pivot_mid - epsilon for value in impulse_mids[:-1]):
                    continue
                if any(value < pivot_mid - epsilon for value in pullback_mids):
                    continue
                depth_ticks = (max(pullback_mids) - pivot_mid) / trade_tick_size
                confirmed = current.mid <= pivot_mid - config.breakout_buffer_ticks * trade_tick_size + epsilon
                direction = "SELL"

            if not confirmed or depth_ticks <= 0:
                continue
            depth_fraction = depth_ticks / abs(displacement_ticks)
            if not (
                config.min_pullback_depth_fraction - 1e-12
                <= depth_fraction
                <= config.max_pullback_depth_fraction + 1e-12
            ):
                continue

            signals.append(
                STR03Signal(
                    time_msc=current.time_msc,
                    sequence=current.sequence,
                    direction=direction,
                    pivot_time_msc=pivot.time_msc,
                    pivot_sequence=pivot.sequence,
                    reference_mid=current.mid,
                    impulse_displacement_ticks=displacement_ticks,
                    pullback_depth_fraction=depth_fraction,
                    pullback_quote_count=pullback_count,
                )
            )
            emitted_pivots.add(pivot_key)
            break

    return tuple(signals)