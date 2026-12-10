from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Literal, Sequence

from .dataset import QuoteTick, validate_tick_order


Direction = Literal["BUY", "SELL"]


@dataclass(frozen=True, slots=True)
class STR02Config:
    """Research mirror of the STR-02 v0.1.6 tick-pullback input contract.

    The max_spread_ticks value must be the effective minimum of the STR-02
    strategy spread ceiling and the EA-wide chart spread ceiling.
    """

    lookback_changes: int
    min_impulse_ticks: float
    min_directional_persistence: float
    min_velocity_ticks_per_second: float
    max_spread_ticks: float
    max_intertick_gap_ms: int
    max_feature_horizon_ms: int
    min_pullback_ticks: float
    max_pullback_ticks: float
    resume_ticks: float
    setup_max_age_ms: int

    def __post_init__(self) -> None:
        if (
            not isinstance(self.lookback_changes, int)
            or isinstance(self.lookback_changes, bool)
            or self.lookback_changes < 2
        ):
            raise ValueError("lookback_changes must be an integer of at least two")
        for name in (
            "min_impulse_ticks",
            "min_velocity_ticks_per_second",
            "max_spread_ticks",
            "min_pullback_ticks",
            "max_pullback_ticks",
            "resume_ticks",
        ):
            value = getattr(self, name)
            if not isinstance(value, (int, float)) or isinstance(value, bool):
                raise ValueError(f"{name} must be numeric")
            if not math.isfinite(value) or value <= 0:
                raise ValueError(f"{name} must be finite and positive")
        persistence = self.min_directional_persistence
        if (
            not isinstance(persistence, (int, float))
            or isinstance(persistence, bool)
            or not math.isfinite(persistence)
            or persistence <= 0
            or persistence > 1
        ):
            raise ValueError("min_directional_persistence must be within (0, 1]")
        if self.max_pullback_ticks <= self.min_pullback_ticks:
            raise ValueError("max_pullback_ticks must exceed min_pullback_ticks")
        for name in (
            "max_intertick_gap_ms",
            "max_feature_horizon_ms",
            "setup_max_age_ms",
        ):
            value = getattr(self, name)
            if not isinstance(value, int) or isinstance(value, bool):
                raise ValueError(f"{name} must be an integer")
            minimum = 100 if name == "setup_max_age_ms" else 1
            if value < minimum:
                raise ValueError(f"{name} must be at least {minimum}")


@dataclass(frozen=True, slots=True)
class STR02Signal:
    time_msc: int
    sequence: int
    direction: Direction
    setup_started_msc: int
    impulse_extreme: float
    pullback_extreme: float
    pullback_depth_ticks: float
    continuation_ticks: float
    reason_code: str = "STR02_TICK_PULLBACK_CONTINUATION_CANDIDATE"


@dataclass(frozen=True, slots=True)
class _Features:
    valid: bool
    displacement_ticks: float
    directional_persistence: float
    velocity_ticks_per_second: float
    spread_ticks: float
    max_intertick_gap_ms: int
    lookback_elapsed_ms: int


def _features_at(
    ticks: Sequence[QuoteTick],
    index: int,
    *,
    lookback_changes: int,
    tick_size: float,
) -> _Features | None:
    if index < lookback_changes:
        return None
    window = ticks[index - lookback_changes : index + 1]
    latest = window[-1]
    oldest = window[0]
    elapsed_ms = latest.time_msc - oldest.time_msc
    if elapsed_ms <= 0:
        return None

    mids = [item.mid for item in window]
    changes = [mids[offset] - mids[offset - 1] for offset in range(1, len(mids))]
    sum_abs_moves = sum(abs(change) for change in changes)
    displacement = mids[-1] - mids[0]
    displacement_ticks = displacement / tick_size
    persistence = (
        min(1.0, abs(displacement) / sum_abs_moves)
        if sum_abs_moves > 0.0
        else 0.0
    )
    max_gap = max(
        window[offset].time_msc - window[offset - 1].time_msc
        for offset in range(1, len(window))
    )
    velocity = displacement_ticks / (elapsed_ms / 1000.0)
    spread_ticks = latest.spread / tick_size
    values = (displacement_ticks, persistence, velocity, spread_ticks)
    if not all(math.isfinite(value) for value in values):
        return None
    return _Features(
        valid=True,
        displacement_ticks=displacement_ticks,
        directional_persistence=persistence,
        velocity_ticks_per_second=velocity,
        spread_ticks=spread_ticks,
        max_intertick_gap_ms=max_gap,
        lookback_elapsed_ms=elapsed_ms,
    )


def evaluate_str02(
    ticks: Sequence[QuoteTick],
    *,
    trade_tick_size: float,
    config: STR02Config,
) -> tuple[STR02Signal, ...]:
    """Replay the current EA's stateful tick impulse -> pullback -> resume logic.

    This mirrors candidate generation only. Cooldown, risk admission, fills and
    position management are handled separately by the replay simulator.
    """
    if not isinstance(trade_tick_size, (int, float)) or isinstance(trade_tick_size, bool):
        raise ValueError("trade_tick_size must be numeric")
    if not math.isfinite(trade_tick_size) or trade_tick_size <= 0:
        raise ValueError("trade_tick_size must be finite and positive")
    ordered = validate_tick_order(ticks)

    setup_direction = 0
    pullback_seen = False
    impulse_extreme = 0.0
    pullback_extreme = 0.0
    setup_started_msc = 0
    signals: list[STR02Signal] = []

    for index, tick in enumerate(ordered):
        features = _features_at(
            ordered,
            index,
            lookback_changes=config.lookback_changes,
            tick_size=trade_tick_size,
        )
        if features is None:
            continue

        # Preserve the EA's fail-closed quality ordering: a bad quote-quality
        # window does not advance or clear an existing setup.
        if (
            features.spread_ticks > config.max_spread_ticks
            or features.max_intertick_gap_ms > config.max_intertick_gap_ms
            or features.lookback_elapsed_ms > config.max_feature_horizon_ms
        ):
            continue

        mid = tick.mid
        if setup_direction == 0:
            direction = (
                1 if features.displacement_ticks > 0
                else (-1 if features.displacement_ticks < 0 else 0)
            )
            if (
                direction == 0
                or abs(features.displacement_ticks) < config.min_impulse_ticks
                or features.directional_persistence < config.min_directional_persistence
                or abs(features.velocity_ticks_per_second) < config.min_velocity_ticks_per_second
            ):
                continue
            setup_direction = direction
            impulse_extreme = mid
            pullback_extreme = mid
            setup_started_msc = tick.time_msc
            pullback_seen = False
            continue

        setup_age = tick.time_msc - setup_started_msc
        if setup_age < 0 or setup_age > config.setup_max_age_ms:
            setup_direction = 0
            pullback_seen = False
            impulse_extreme = 0.0
            pullback_extreme = 0.0
            setup_started_msc = 0
            continue

        if setup_direction > 0:
            if not pullback_seen:
                if mid > impulse_extreme:
                    impulse_extreme = mid
                adverse = (impulse_extreme - mid) / trade_tick_size
                if adverse > config.max_pullback_ticks:
                    setup_direction = 0
                    pullback_seen = False
                    impulse_extreme = 0.0
                    pullback_extreme = 0.0
                    setup_started_msc = 0
                    continue
                if adverse >= config.min_pullback_ticks:
                    pullback_seen = True
                    pullback_extreme = mid
                else:
                    continue

            if mid < pullback_extreme:
                pullback_extreme = mid
            adverse = (impulse_extreme - pullback_extreme) / trade_tick_size
            favourable = (mid - pullback_extreme) / trade_tick_size
            direction_name: Direction = "BUY"
        else:
            if not pullback_seen:
                if mid < impulse_extreme:
                    impulse_extreme = mid
                adverse = (mid - impulse_extreme) / trade_tick_size
                if adverse > config.max_pullback_ticks:
                    setup_direction = 0
                    pullback_seen = False
                    impulse_extreme = 0.0
                    pullback_extreme = 0.0
                    setup_started_msc = 0
                    continue
                if adverse >= config.min_pullback_ticks:
                    pullback_seen = True
                    pullback_extreme = mid
                else:
                    continue

            if mid > pullback_extreme:
                pullback_extreme = mid
            adverse = (pullback_extreme - impulse_extreme) / trade_tick_size
            favourable = (pullback_extreme - mid) / trade_tick_size
            direction_name = "SELL"

        if adverse > config.max_pullback_ticks:
            setup_direction = 0
            pullback_seen = False
            impulse_extreme = 0.0
            pullback_extreme = 0.0
            setup_started_msc = 0
            continue

        if favourable >= config.resume_ticks:
            signals.append(
                STR02Signal(
                    time_msc=tick.time_msc,
                    sequence=tick.sequence,
                    direction=direction_name,
                    setup_started_msc=setup_started_msc,
                    impulse_extreme=impulse_extreme,
                    pullback_extreme=pullback_extreme,
                    pullback_depth_ticks=adverse,
                    continuation_ticks=favourable,
                )
            )
            setup_direction = 0
            pullback_seen = False
            impulse_extreme = 0.0
            pullback_extreme = 0.0
            setup_started_msc = 0

    return tuple(signals)