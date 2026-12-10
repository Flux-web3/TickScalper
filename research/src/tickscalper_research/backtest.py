from __future__ import annotations

import math
from dataclasses import dataclass
from typing import Literal, Sequence

from .costs import CostModel
from .dataset import QuoteTick, validate_tick_order


Direction = Literal["BUY", "SELL"]


@dataclass(frozen=True, slots=True)
class ReplaySignal:
    signal_id: str
    time_msc: int
    sequence: int
    direction: Direction

    def __post_init__(self) -> None:
        if not isinstance(self.signal_id, str) or not self.signal_id.strip():
            raise ValueError("signal_id is required")
        if (
            not isinstance(self.time_msc, int) or isinstance(self.time_msc, bool)
            or not isinstance(self.sequence, int) or isinstance(self.sequence, bool)
            or self.time_msc <= 0 or self.sequence < 0
        ):
            raise ValueError("signal time and sequence are invalid")
        if self.direction not in ("BUY", "SELL"):
            raise ValueError("direction must be BUY or SELL")


@dataclass(frozen=True, slots=True)
class SwapRollover:
    # UTC epoch milliseconds after converting the broker's documented server
    # rollover time and DST rule for this specific historical date.
    time_msc: int
    multiplier: float = 1.0

    def __post_init__(self) -> None:
        if (
            not isinstance(self.time_msc, int)
            or isinstance(self.time_msc, bool)
            or self.time_msc <= 0
        ):
            raise ValueError("swap rollover time_msc must be a positive integer")
        if (
            not isinstance(self.multiplier, (int, float))
            or isinstance(self.multiplier, bool)
            or not math.isfinite(self.multiplier)
            or self.multiplier <= 0
        ):
            raise ValueError("swap rollover multiplier must be a finite positive number")


@dataclass(frozen=True, slots=True)
class ReplayConfig:
    instrument: str
    broker_server: str
    volume_lots: float
    starting_equity_currency: float
    initial_stop_ticks: float
    trailing_activation_ticks: float
    trailing_distance_ticks: float
    trailing_step_ticks: float
    max_holding_ms: int
    max_spread_ticks: float
    max_entry_gap_ms: int
    entry_cooldown_ms: int = 0
    swap_rollovers: tuple[SwapRollover, ...] = ()
    swap_schedule_complete: bool = False

    def __post_init__(self) -> None:
        if (
            not isinstance(self.instrument, str) or not self.instrument.strip()
            or not isinstance(self.broker_server, str) or not self.broker_server.strip()
        ):
            raise ValueError("instrument and broker_server are required")
        for name in (
            "volume_lots",
            "starting_equity_currency",
            "initial_stop_ticks",
            "trailing_activation_ticks",
            "trailing_distance_ticks",
            "trailing_step_ticks",
            "max_spread_ticks",
        ):
            value = getattr(self, name)
            if (
                not isinstance(value, (int, float))
                or isinstance(value, bool)
                or not math.isfinite(value)
                or value <= 0
            ):
                raise ValueError(f"{name} must be a finite positive number")
        for name in ("max_holding_ms", "max_entry_gap_ms"):
            value = getattr(self, name)
            if not isinstance(value, int) or isinstance(value, bool) or value <= 0:
                raise ValueError(f"{name} must be a positive integer")
        if (
            not isinstance(self.entry_cooldown_ms, int)
            or isinstance(self.entry_cooldown_ms, bool)
            or self.entry_cooldown_ms < 0
        ):
            raise ValueError("entry_cooldown_ms must be a non-negative integer")
        if not isinstance(self.swap_rollovers, tuple):
            raise ValueError("swap_rollovers must be an immutable tuple")
        previous = 0
        for rollover in self.swap_rollovers:
            if not isinstance(rollover, SwapRollover):
                raise ValueError("swap_rollovers may only contain SwapRollover records")
            if rollover.time_msc <= previous:
                raise ValueError("swap rollover timestamps must be strictly increasing")
            previous = rollover.time_msc
        if not isinstance(self.swap_schedule_complete, bool):
            raise ValueError("swap_schedule_complete must be boolean")


@dataclass(frozen=True, slots=True)
class ReplayRejection:
    signal_id: str
    time_msc: int
    sequence: int
    reason: str


@dataclass(frozen=True, slots=True)
class ReplayTrade:
    signal_id: str
    direction: Direction
    entry_time_msc: int
    entry_sequence: int
    exit_time_msc: int
    exit_sequence: int
    entry_fill_price: float
    exit_fill_price: float
    initial_stop_price: float
    final_stop_price: float
    exit_reason: Literal["INITIAL_STOP", "TRAILING_STOP", "MAX_HOLD"]
    volume_lots: float
    holding_ms: int
    entry_spread_ticks: float
    exit_spread_ticks: float
    gross_pnl_currency: float
    commission_currency: float
    other_fees_currency: float
    swap_charge_currency: float
    slippage_cost_currency: float
    net_pnl_currency: float
    mae_ticks: float
    mfe_ticks: float
    mae_currency: float
    mfe_currency: float
    trailing_stop_updates: int
    swap_rollover_count: int


@dataclass(frozen=True, slots=True)
class OpenPositionSnapshot:
    signal_id: str
    direction: Direction
    entry_time_msc: int
    entry_sequence: int
    last_time_msc: int
    last_sequence: int
    entry_fill_price: float
    last_executable_price: float
    stop_price: float
    volume_lots: float
    unrealized_gross_currency: float
    estimated_net_liquidation_currency: float
    accrued_swap_charge_currency: float
    mae_ticks: float
    mfe_ticks: float
    mae_currency: float
    mfe_currency: float
    trailing_stop_updates: int


@dataclass(frozen=True, slots=True)
class ReplayMetrics:
    closed_trade_count: int
    win_count: int
    loss_count: int
    win_rate: float
    gross_profit_currency: float
    gross_loss_currency: float
    net_profit_currency: float
    profit_factor: float | None
    expectancy_per_trade_currency: float
    average_win_currency: float
    average_loss_currency: float
    total_commission_currency: float
    total_other_fees_currency: float
    total_swap_charge_currency: float
    total_slippage_cost_currency: float
    average_mae_currency: float
    average_mfe_currency: float
    average_holding_ms: float
    max_realized_drawdown_currency: float
    max_realized_drawdown_percent: float
    ending_realized_equity_currency: float


@dataclass(frozen=True, slots=True)
class ReplayResult:
    trades: tuple[ReplayTrade, ...]
    rejections: tuple[ReplayRejection, ...]
    open_position: OpenPositionSnapshot | None
    metrics: ReplayMetrics


@dataclass(slots=True)
class _OpenPosition:
    signal: ReplaySignal
    entry_tick: QuoteTick
    entry_fill: float
    initial_stop: float
    stop: float
    entry_spread_ticks: float
    mae_ticks: float = 0.0
    mfe_ticks: float = 0.0
    trailing_stop_updates: int = 0


def _signed_move_ticks(direction: Direction, entry_price: float, exit_price: float, tick_size: float) -> float:
    if direction == "BUY":
        return (exit_price - entry_price) / tick_size
    return (entry_price - exit_price) / tick_size


def _pnl_currency(ticks: float, costs: CostModel, volume_lots: float) -> float:
    return ticks * costs.tick_value_per_lot * volume_lots


def _swap_charge(
    direction: Direction,
    entry_time_msc: int,
    exit_time_msc: int,
    costs: CostModel,
    config: ReplayConfig,
) -> tuple[float, int]:
    rate = costs.swap_long_per_lot_per_day if direction == "BUY" else costs.swap_short_per_lot_per_day
    applicable = [
        item for item in config.swap_rollovers
        if entry_time_msc < item.time_msc <= exit_time_msc
    ]
    charge = sum(rate * item.multiplier * config.volume_lots for item in applicable)
    return charge, len(applicable)


def _entry_fill(tick: QuoteTick, direction: Direction, costs: CostModel) -> float:
    slippage = costs.slippage_ticks_per_side * costs.tick_size
    if direction == "BUY":
        return tick.ask + slippage
    return tick.bid - slippage


def _exit_fill(tick: QuoteTick, direction: Direction, costs: CostModel) -> float:
    slippage = costs.slippage_ticks_per_side * costs.tick_size
    if direction == "BUY":
        return tick.bid - slippage
    return tick.ask + slippage


def _executable_exit_quote(tick: QuoteTick, direction: Direction) -> float:
    return tick.bid if direction == "BUY" else tick.ask


def _close_trade(
    position: _OpenPosition,
    tick: QuoteTick,
    reason: Literal["INITIAL_STOP", "TRAILING_STOP", "MAX_HOLD"],
    costs: CostModel,
    config: ReplayConfig,
) -> ReplayTrade:
    direction = position.signal.direction
    exit_fill = _exit_fill(tick, direction, costs)
    gross_ticks = _signed_move_ticks(direction, position.entry_fill, exit_fill, costs.tick_size)
    gross = _pnl_currency(gross_ticks, costs, config.volume_lots)

    commission = costs.commission_per_lot_per_side * config.volume_lots * 2.0
    other_fees = costs.other_fees_per_lot_per_side * config.volume_lots * 2.0
    swap, rollover_count = _swap_charge(
        direction,
        position.entry_tick.time_msc,
        tick.time_msc,
        costs,
        config,
    )
    slippage_cost = costs.slippage_ticks_per_side * costs.tick_value_per_lot * config.volume_lots * 2.0
    net = gross - commission - other_fees - swap
    return ReplayTrade(
        signal_id=position.signal.signal_id,
        direction=direction,
        entry_time_msc=position.entry_tick.time_msc,
        entry_sequence=position.entry_tick.sequence,
        exit_time_msc=tick.time_msc,
        exit_sequence=tick.sequence,
        entry_fill_price=position.entry_fill,
        exit_fill_price=exit_fill,
        initial_stop_price=position.initial_stop,
        final_stop_price=position.stop,
        exit_reason=reason,
        volume_lots=config.volume_lots,
        holding_ms=tick.time_msc - position.entry_tick.time_msc,
        entry_spread_ticks=position.entry_spread_ticks,
        exit_spread_ticks=tick.spread / costs.tick_size,
        gross_pnl_currency=gross,
        commission_currency=commission,
        other_fees_currency=other_fees,
        swap_charge_currency=swap,
        slippage_cost_currency=slippage_cost,
        net_pnl_currency=net,
        mae_ticks=position.mae_ticks,
        mfe_ticks=position.mfe_ticks,
        mae_currency=_pnl_currency(position.mae_ticks, costs, config.volume_lots),
        mfe_currency=_pnl_currency(position.mfe_ticks, costs, config.volume_lots),
        trailing_stop_updates=position.trailing_stop_updates,
        swap_rollover_count=rollover_count,
    )


def _mark_open_position(
    position: _OpenPosition,
    tick: QuoteTick,
    costs: CostModel,
    config: ReplayConfig,
) -> tuple[float, float, float]:
    mark_price = _executable_exit_quote(tick, position.signal.direction)
    mark_ticks = _signed_move_ticks(
        position.signal.direction, position.entry_fill, mark_price, costs.tick_size
    )
    position.mae_ticks = min(position.mae_ticks, mark_ticks)
    position.mfe_ticks = max(position.mfe_ticks, mark_ticks)
    mark_currency = _pnl_currency(mark_ticks, costs, config.volume_lots)
    return mark_price, mark_ticks, mark_currency


def _summarize(
    trades: Sequence[ReplayTrade],
    starting_equity: float,
) -> ReplayMetrics:
    count = len(trades)
    net_values = [trade.net_pnl_currency for trade in trades]
    gross_values = [trade.gross_pnl_currency for trade in trades]
    gross_profit = sum(value for value in gross_values if value > 0)
    gross_loss = sum(value for value in gross_values if value < 0)
    net_profit = sum(net_values)
    wins = [value for value in net_values if value > 0]
    losses = [value for value in net_values if value < 0]
    net_winning_total = sum(value for value in wins)
    net_losing_total = sum(value for value in losses)

    equity = starting_equity
    peak = starting_equity
    max_drawdown = 0.0
    max_drawdown_percent = 0.0
    for value in net_values:
        equity += value
        peak = max(peak, equity)
        drawdown = max(0.0, peak - equity)
        max_drawdown = max(max_drawdown, drawdown)
        if peak > 0:
            max_drawdown_percent = max(max_drawdown_percent, drawdown / peak * 100.0)

    return ReplayMetrics(
        closed_trade_count=count,
        win_count=len(wins),
        loss_count=len(losses),
        win_rate=(len(wins) / count if count else 0.0),
        gross_profit_currency=gross_profit,
        gross_loss_currency=gross_loss,
        net_profit_currency=net_profit,
        profit_factor=(net_winning_total / abs(net_losing_total) if net_losing_total < 0 else None),
        expectancy_per_trade_currency=(net_profit / count if count else 0.0),
        average_win_currency=(sum(wins) / len(wins) if wins else 0.0),
        average_loss_currency=(sum(losses) / len(losses) if losses else 0.0),
        total_commission_currency=sum(item.commission_currency for item in trades),
        total_other_fees_currency=sum(item.other_fees_currency for item in trades),
        total_swap_charge_currency=sum(item.swap_charge_currency for item in trades),
        total_slippage_cost_currency=sum(item.slippage_cost_currency for item in trades),
        average_mae_currency=(sum(item.mae_currency for item in trades) / count if count else 0.0),
        average_mfe_currency=(sum(item.mfe_currency for item in trades) / count if count else 0.0),
        average_holding_ms=(sum(item.holding_ms for item in trades) / count if count else 0.0),
        max_realized_drawdown_currency=max_drawdown,
        max_realized_drawdown_percent=max_drawdown_percent,
        ending_realized_equity_currency=equity,
    )


def simulate_signals(
    ticks: Sequence[QuoteTick],
    signals: Sequence[ReplaySignal],
    *,
    costs: CostModel,
    config: ReplayConfig,
) -> ReplayResult:
    """Replay candidate signals against the next quote and conservative exit rules.

    This is a single-position, single-instrument research simulator. It has no
    connection to MT5 or the live EA. Entry is always on the first quote strictly
    after the signal quote; fills use ask for BUY / bid for SELL plus adverse
    modelled slippage. Exits use the opposite executable side plus adverse
    slippage. Spread is therefore included once in executable prices.
    """
    ordered = validate_tick_order(ticks)
    if config.instrument != costs.symbol or config.broker_server != costs.server:
        raise ValueError("replay instrument/server must exactly match the cost model")
    has_swap = costs.swap_long_per_lot_per_day != 0 or costs.swap_short_per_lot_per_day != 0
    if has_swap and not config.swap_schedule_complete:
        raise ValueError("non-zero swap rates require a complete broker rollover schedule")
    if config.swap_rollovers and (
        config.swap_rollovers[0].time_msc < ordered[0].time_msc
        or config.swap_rollovers[-1].time_msc > ordered[-1].time_msc
    ):
        raise ValueError("swap rollover events must fall within the replay dataset range")

    index_by_identity = {
        (tick.time_msc, tick.sequence): index for index, tick in enumerate(ordered)
    }
    signal_events: dict[int, ReplaySignal] = {}
    seen_ids: set[str] = set()
    seen_signal_quotes: set[tuple[int, int]] = set()
    for signal in signals:
        identity = (signal.time_msc, signal.sequence)
        if signal.signal_id in seen_ids:
            raise ValueError("signal_id values must be unique")
        if identity in seen_signal_quotes:
            raise ValueError("at most one replay signal is allowed per quote")
        if identity not in index_by_identity:
            raise ValueError("every replay signal must reference an exact source quote")
        seen_ids.add(signal.signal_id)
        seen_signal_quotes.add(identity)
        signal_events[index_by_identity[identity]] = signal

    trades: list[ReplayTrade] = []
    rejections: list[ReplayRejection] = []
    active: _OpenPosition | None = None
    pending: tuple[ReplaySignal, int] | None = None
    cooldown_until_msc = 0
    epsilon = costs.tick_size * 1e-9
    per_side_fee = (
        costs.commission_per_lot_per_side + costs.other_fees_per_lot_per_side
    ) * config.volume_lots

    for index, tick in enumerate(ordered):
        if active is not None:
            mark_price, mark_ticks, _ = _mark_open_position(active, tick, costs, config)
            direction = active.signal.direction
            stop_hit = (
                tick.bid <= active.stop + epsilon
                if direction == "BUY"
                else tick.ask >= active.stop - epsilon
            )
            held_ms = tick.time_msc - active.entry_tick.time_msc
            if stop_hit:
                reason: Literal["INITIAL_STOP", "TRAILING_STOP", "MAX_HOLD"] = (
                    "TRAILING_STOP" if active.trailing_stop_updates > 0 else "INITIAL_STOP"
                )
                trades.append(_close_trade(active, tick, reason, costs, config))
                active = None
            elif held_ms >= config.max_holding_ms:
                trades.append(_close_trade(active, tick, "MAX_HOLD", costs, config))
                active = None
            else:
                favorable_ticks = mark_ticks
                if favorable_ticks >= config.trailing_activation_ticks:
                    if direction == "BUY":
                        proposed_stop = tick.bid - config.trailing_distance_ticks * costs.tick_size
                        if proposed_stop >= active.stop + config.trailing_step_ticks * costs.tick_size - epsilon:
                            active.stop = proposed_stop
                            active.trailing_stop_updates += 1
                    else:
                        proposed_stop = tick.ask + config.trailing_distance_ticks * costs.tick_size
                        if proposed_stop <= active.stop - config.trailing_step_ticks * costs.tick_size + epsilon:
                            active.stop = proposed_stop
                            active.trailing_stop_updates += 1

        if pending is not None and pending[1] == index:
            signal = pending[0]
            fill = _entry_fill(tick, signal.direction, costs)
            if signal.direction == "BUY":
                initial_stop = fill - config.initial_stop_ticks * costs.tick_size
            else:
                initial_stop = fill + config.initial_stop_ticks * costs.tick_size
            active = _OpenPosition(
                signal=signal,
                entry_tick=tick,
                entry_fill=fill,
                initial_stop=initial_stop,
                stop=initial_stop,
                entry_spread_ticks=tick.spread / costs.tick_size,
            )
            # The EA applies its per-strategy cooldown when an entry attempt
            # passes quote/ownership gates, not when the position later closes.
            cooldown_until_msc = tick.time_msc + config.entry_cooldown_ms
            pending = None

        signal = signal_events.get(index)
        if signal is None:
            continue
        reason = None
        if active is not None:
            reason = "POSITION_ALREADY_OPEN"
        elif pending is not None:
            reason = "ENTRY_ALREADY_PENDING"
        elif tick.time_msc < cooldown_until_msc:
            reason = "ENTRY_COOLDOWN"
        elif index + 1 >= len(ordered):
            reason = "NO_NEXT_QUOTE"
        else:
            next_tick = ordered[index + 1]
            if next_tick.time_msc - tick.time_msc > config.max_entry_gap_ms:
                reason = "NEXT_QUOTE_GAP"
            elif next_tick.spread / costs.tick_size > config.max_spread_ticks:
                reason = "ENTRY_SPREAD_GATE"

        if reason is not None:
            rejections.append(
                ReplayRejection(
                    signal_id=signal.signal_id,
                    time_msc=signal.time_msc,
                    sequence=signal.sequence,
                    reason=reason,
                )
            )
        else:
            pending = (signal, index + 1)

    open_snapshot = None
    if active is not None:
        last_tick = ordered[-1]
        mark_price, _, mark_currency = _mark_open_position(active, last_tick, costs, config)
        entry_fees = per_side_fee
        accrued_swap, _ = _swap_charge(
            active.signal.direction,
            active.entry_tick.time_msc,
            last_tick.time_msc,
            costs,
            config,
        )
        estimated_exit_fees = per_side_fee
        estimated_exit_slippage = (
            costs.slippage_ticks_per_side * costs.tick_value_per_lot * config.volume_lots
        )
        open_snapshot = OpenPositionSnapshot(
            signal_id=active.signal.signal_id,
            direction=active.signal.direction,
            entry_time_msc=active.entry_tick.time_msc,
            entry_sequence=active.entry_tick.sequence,
            last_time_msc=last_tick.time_msc,
            last_sequence=last_tick.sequence,
            entry_fill_price=active.entry_fill,
            last_executable_price=mark_price,
            stop_price=active.stop,
            volume_lots=config.volume_lots,
            unrealized_gross_currency=mark_currency,
            estimated_net_liquidation_currency=(
                mark_currency - entry_fees - estimated_exit_fees
                - estimated_exit_slippage - accrued_swap
            ),
            accrued_swap_charge_currency=accrued_swap,
            mae_ticks=active.mae_ticks,
            mfe_ticks=active.mfe_ticks,
            mae_currency=_pnl_currency(active.mae_ticks, costs, config.volume_lots),
            mfe_currency=_pnl_currency(active.mfe_ticks, costs, config.volume_lots),
            trailing_stop_updates=active.trailing_stop_updates,
        )

    return ReplayResult(
        trades=tuple(trades),
        rejections=tuple(rejections),
        open_position=open_snapshot,
        metrics=_summarize(trades, config.starting_equity_currency),
    )