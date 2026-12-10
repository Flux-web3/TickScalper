from __future__ import annotations

import unittest

from tickscalper_research.backtest import (
    ReplayConfig,
    ReplaySignal,
    SwapRollover,
    simulate_signals,
)
from tickscalper_research.costs import CostModel
from tickscalper_research.dataset import QuoteTick


TICK_SIZE = 0.0001


def quote(
    index: int,
    mid: float,
    *,
    spread_ticks: float = 1.0,
    time_msc: int | None = None,
) -> QuoteTick:
    spread = TICK_SIZE * spread_ticks
    return QuoteTick(
        time_msc=(100_000 + index * 100 if time_msc is None else time_msc),
        sequence=index,
        bid=mid - spread / 2,
        ask=mid + spread / 2,
        last=0.0,
        volume=0,
        volume_real=0.0,
        flags=0,
    )


def costs(
    *,
    slippage_ticks: float = 0.5,
    commission: float = 1.0,
    other_fees: float = 0.5,
    swap_long: float = 0.0,
    swap_short: float = 0.0,
) -> CostModel:
    return CostModel(
        broker="Tickmill",
        server="Tickmill-Demo",
        symbol="EURUSD",
        account_currency="USD",
        execution_price_mode="bid_ask",
        tick_size=TICK_SIZE,
        tick_value_per_lot=10.0,
        commission_per_lot_per_side=commission,
        other_fees_per_lot_per_side=other_fees,
        slippage_ticks_per_side=slippage_ticks,
        swap_long_per_lot_per_day=swap_long,
        swap_short_per_lot_per_day=swap_short,
        captured_at_utc="2026-12-10T00:00:00Z",
        source_evidence_sha256="a" * 64,
    )


def config(**overrides) -> ReplayConfig:
    values = {
        "instrument": "EURUSD",
        "broker_server": "Tickmill-Demo",
        "volume_lots": 0.1,
        "starting_equity_currency": 1_000.0,
        "initial_stop_ticks": 10.0,
        "trailing_activation_ticks": 100.0,
        "trailing_distance_ticks": 2.0,
        "trailing_step_ticks": 1.0,
        "max_holding_ms": 200,
        "max_spread_ticks": 3.0,
        "max_entry_gap_ms": 200,
    }
    values.update(overrides)
    return ReplayConfig(**values)


def signal(index: int, direction: str = "BUY", signal_id: str | None = None) -> ReplaySignal:
    return ReplaySignal(
        signal_id=signal_id or f"signal-{index}",
        time_msc=100_000 + index * 100,
        sequence=index,
        direction=direction,  # type: ignore[arg-type]
    )


class ReplayExecutionTests(unittest.TestCase):

    def test_replay_config_rejects_boolean_numbers_and_mutable_swap_schedule(self):
        with self.assertRaisesRegex(ValueError, "volume_lots"):
            config(volume_lots=True)
        with self.assertRaisesRegex(ValueError, "swap_rollovers must be an immutable tuple"):
            config(swap_rollovers=[SwapRollover(100_100)])

    def test_signal_and_swap_records_reject_boolean_identity_fields(self):
        with self.assertRaisesRegex(ValueError, "signal time and sequence"):
            ReplaySignal("bad-sequence", 100_000, True, "BUY")
        with self.assertRaisesRegex(ValueError, "time_msc must be a positive integer"):
            SwapRollover(True)
        with self.assertRaisesRegex(ValueError, "multiplier must be a finite positive number"):
            SwapRollover(100_100, multiplier=True)


    def test_buy_uses_next_quote_bid_ask_and_adverse_slippage_once(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.1002),
            quote(3, 1.1003),
        ]
        result = simulate_signals(ticks, [signal(0)], costs=costs(), config=config())
        self.assertEqual(len(result.trades), 1)
        trade = result.trades[0]
        self.assertEqual(trade.entry_time_msc, ticks[1].time_msc)
        self.assertEqual(trade.exit_time_msc, ticks[3].time_msc)
        self.assertAlmostEqual(trade.entry_fill_price, ticks[1].ask + 0.5 * TICK_SIZE)
        self.assertAlmostEqual(trade.exit_fill_price, ticks[3].bid - 0.5 * TICK_SIZE)
        self.assertAlmostEqual(trade.gross_pnl_currency, 1.0)
        self.assertAlmostEqual(trade.commission_currency, 0.2)
        self.assertAlmostEqual(trade.other_fees_currency, 0.1)
        self.assertAlmostEqual(trade.slippage_cost_currency, 1.0)
        self.assertAlmostEqual(trade.net_pnl_currency, 0.7)
        self.assertEqual(trade.exit_reason, "MAX_HOLD")

    def test_sell_uses_bid_to_enter_and_ask_to_exit(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.0998),
            quote(3, 1.0995),
        ]
        result = simulate_signals(
            ticks, [signal(0, "SELL")], costs=costs(), config=config()
        )
        trade = result.trades[0]
        self.assertLess(trade.entry_fill_price, ticks[1].bid)
        self.assertGreater(trade.exit_fill_price, ticks[3].ask)
        self.assertEqual(trade.direction, "SELL")
        self.assertEqual(trade.exit_reason, "MAX_HOLD")
        self.assertGreater(trade.gross_pnl_currency, 0)

    def test_gap_through_initial_stop_fills_at_available_quote_not_stop_price(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.0995),
        ]
        result = simulate_signals(
            ticks,
            [signal(0)],
            costs=costs(slippage_ticks=0.0, commission=0.0, other_fees=0.0),
            config=config(initial_stop_ticks=2.0, max_holding_ms=5_000),
        )
        trade = result.trades[0]
        self.assertEqual(trade.exit_reason, "INITIAL_STOP")
        self.assertLess(trade.exit_fill_price, trade.initial_stop_price)
        self.assertLess(trade.net_pnl_currency, -2.0)

    def test_trailing_stop_only_moves_in_favourable_direction(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.1005),
            quote(3, 1.1002),
        ]
        result = simulate_signals(
            ticks,
            [signal(0)],
            costs=costs(slippage_ticks=0.0, commission=0.0, other_fees=0.0),
            config=config(
                initial_stop_ticks=10.0,
                trailing_activation_ticks=2.0,
                trailing_distance_ticks=2.0,
                trailing_step_ticks=1.0,
                max_holding_ms=5_000,
            ),
        )
        trade = result.trades[0]
        self.assertEqual(trade.exit_reason, "TRAILING_STOP")
        self.assertEqual(trade.trailing_stop_updates, 1)
        self.assertGreater(trade.final_stop_price, trade.initial_stop_price)

    def test_end_of_dataset_position_is_censored_not_force_closed(self):
        ticks = [quote(0, 1.1000), quote(1, 1.1000), quote(2, 1.1001)]
        result = simulate_signals(
            ticks,
            [signal(0)],
            costs=costs(),
            config=config(max_holding_ms=10_000),
        )
        self.assertEqual(result.trades, ())
        self.assertIsNotNone(result.open_position)
        self.assertEqual(result.metrics.closed_trade_count, 0)
        self.assertEqual(result.open_position.signal_id, "signal-0")

    def test_signal_on_last_quote_is_rejected_without_lookahead(self):
        ticks = [quote(0, 1.1000)]
        result = simulate_signals(ticks, [signal(0)], costs=costs(), config=config())
        self.assertEqual(result.trades, ())
        self.assertEqual(len(result.rejections), 1)
        self.assertEqual(result.rejections[0].reason, "NO_NEXT_QUOTE")

    def test_signals_while_position_is_open_are_rejected(self):
        ticks = [quote(i, 1.1000 + i * TICK_SIZE * 0.1) for i in range(5)]
        result = simulate_signals(
            ticks,
            [signal(0), signal(2, "SELL", "signal-2")],
            costs=costs(),
            config=config(max_holding_ms=10_000),
        )
        self.assertEqual(len(result.rejections), 1)
        self.assertEqual(result.rejections[0].reason, "POSITION_ALREADY_OPEN")
        self.assertIsNotNone(result.open_position)

    def test_entry_rejects_excessive_next_quote_gap(self):
        ticks = [
            quote(0, 1.1000, time_msc=100_000),
            quote(1, 1.1000, time_msc=100_500),
        ]
        result = simulate_signals(
            ticks,
            [signal(0)],
            costs=costs(),
            config=config(max_entry_gap_ms=100),
        )
        self.assertEqual(result.rejections[0].reason, "NEXT_QUOTE_GAP")
        self.assertIsNone(result.open_position)

    def test_entry_rejects_excessive_spread_but_never_blocks_an_exit(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000, spread_ticks=5.0),
        ]
        result = simulate_signals(
            ticks,
            [signal(0)],
            costs=costs(),
            config=config(max_spread_ticks=2.0),
        )
        self.assertEqual(result.rejections[0].reason, "ENTRY_SPREAD_GATE")
        self.assertEqual(result.trades, ())

    def test_swap_requires_complete_schedule_and_applies_signed_rollover(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.1001),
            quote(3, 1.1003),
        ]
        swap_costs = costs(swap_long=-3.0, swap_short=4.0)
        with self.assertRaisesRegex(ValueError, "complete broker rollover schedule"):
            simulate_signals(ticks, [signal(0)], costs=swap_costs, config=config())

        replay_config = config(
            swap_rollovers=(SwapRollover(100_200, multiplier=3.0),),
            swap_schedule_complete=True,
        )
        result = simulate_signals(
            ticks, [signal(0)], costs=swap_costs, config=replay_config
        )
        trade = result.trades[0]
        self.assertEqual(trade.swap_rollover_count, 1)
        self.assertAlmostEqual(trade.swap_charge_currency, -0.9)
        self.assertGreater(trade.net_pnl_currency, trade.gross_pnl_currency - 1.0)

    def test_cost_model_must_match_instrument_and_server(self):
        ticks = [quote(0, 1.1000), quote(1, 1.1000)]
        with self.assertRaisesRegex(ValueError, "match the cost model"):
            simulate_signals(
                ticks,
                [signal(0)],
                costs=costs(),
                config=config(broker_server="Different-Demo"),
            )

    def test_replay_signal_must_reference_an_exact_source_quote(self):
        ticks = [quote(0, 1.1000), quote(1, 1.1000)]
        invalid = ReplaySignal(
            signal_id="missing",
            time_msc=999_999,
            sequence=77,
            direction="BUY",
        )
        with self.assertRaisesRegex(ValueError, "exact source quote"):
            simulate_signals(ticks, [invalid], costs=costs(), config=config())

    def test_metrics_use_net_profit_factor_and_realized_equity_drawdown(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.1003),
            quote(3, 1.0990),
        ]
        result = simulate_signals(
            ticks,
            [signal(0)],
            costs=costs(slippage_ticks=0.0, commission=0.0, other_fees=0.0),
            config=config(max_holding_ms=200, initial_stop_ticks=2.0),
        )
        metrics = result.metrics
        self.assertEqual(metrics.closed_trade_count, 1)
        self.assertEqual(metrics.loss_count, 1)
        self.assertLess(metrics.net_profit_currency, 0)
        self.assertAlmostEqual(
            metrics.ending_realized_equity_currency,
            1_000.0 + metrics.net_profit_currency,
        )
        self.assertGreater(metrics.max_realized_drawdown_currency, 0)
        self.assertEqual(metrics.profit_factor, 0.0)


    def test_entry_cooldown_starts_at_entry_attempt_not_position_close(self):
        ticks = [
            quote(0, 1.1000),
            quote(1, 1.1000),
            quote(2, 1.0990),
            quote(3, 1.0990),
            quote(4, 1.0990),
            quote(5, 1.0990),
            quote(6, 1.0990),
            quote(7, 1.0990),
        ]
        result = simulate_signals(
            ticks,
            [signal(0, "BUY", "first"), signal(6, "BUY", "second")],
            costs=costs(slippage_ticks=0.0, commission=0.0, other_fees=0.0),
            config=config(
                initial_stop_ticks=1.0,
                trailing_activation_ticks=100.0,
                max_holding_ms=10_000,
                entry_cooldown_ms=500,
            ),
        )
        self.assertEqual(len(result.trades), 1)
        self.assertEqual(result.trades[0].signal_id, "first")
        self.assertIsNotNone(result.open_position)
        self.assertEqual(result.open_position.signal_id, "second")
        self.assertEqual(result.rejections, ())


if __name__ == "__main__":
    unittest.main()