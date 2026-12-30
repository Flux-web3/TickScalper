"""The offline Stop-Limit evaluator against cases worked out by hand."""
import math
import random
import sys
import unittest
from dataclasses import replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "model"))
import stop_limit_evaluation as ev  # noqa: E402
from stop_limit_evaluation import Assumptions, Order, Quotes, evaluate  # noqa: E402

A = Assumptions(tick=1.0, latency_ms=100, commission_ticks=6.0, stop_slippage_ticks=2.0)
# Spread 2. Buy: trigger 110, limit 105, stop 95, target 125, dead at 10,000.
BUY = Order(1000, 0, 110.0, 105.0, 95.0, 125.0, 10_000)


def book(*rows):
    """(ms, bid) with ask = bid + 2"""
    return Quotes([r[0] for r in rows], [float(r[1]) for r in rows], [float(r[1]) + 2 for r in rows]).check()


def mirror(quotes, order, around=1000.0):
    flip = lambda p: around - p if p else 0.0
    return (Quotes(quotes.ms, [flip(a) for a in quotes.ask], [flip(b) for b in quotes.bid]),
            replace(order, side=1, trigger=flip(order.trigger), limit=flip(order.limit),
                    stop_loss=flip(order.stop_loss), take_profit=flip(order.take_profit)))


class ByHand(unittest.TestCase):
    def both(self, quotes, order=BUY, a=A):
        """The Sell mirror image must give the same answer."""
        buy, sell = evaluate(quotes, order, a), evaluate(*mirror(quotes, order), a)
        self.assertEqual((buy.status, buy.triggered_ms, buy.filled_ms, buy.ended_ms), (sell.status, sell.triggered_ms, sell.filled_ms, sell.ended_ms))
        self.assertAlmostEqual(buy.net_ticks, sell.net_ticks)
        return buy

    def test_target(self):
        o = self.both(book((900, 100), (2000, 108), (3000, 103), (4000, 124), (5000, 130)))
        self.assertEqual((o.status, o.triggered_ms, o.filled_ms, o.ended_ms), (ev.TARGET, 2000, 3000, 5000))
        self.assertEqual((o.gross_ticks, o.net_ticks, o.risk_ticks), (20.0, 14.0, 10.0))
        self.assertAlmostEqual(o.r, 1.4)

    def test_stop_pays_the_gap_and_slippage(self):
        o = self.both(book((900, 100), (2000, 108), (3000, 103), (4000, 90)))
        self.assertEqual((o.status, o.gross_ticks, o.net_ticks), (ev.STOP, -15.0, -23.0))

    def test_a_drop_through_limit_and_stop_fills_and_stops_at_once(self):
        o = self.both(book((900, 100), (2000, 108), (3000, 80), (4000, 200)))
        self.assertEqual((o.status, o.filled_ms, o.ended_ms, o.gross_ticks), (ev.STOP, 3000, 3000, -25.0))

    def test_runs_away_without_coming_back(self):
        o = self.both(book((900, 100), (2000, 108), (3000, 150), (12_000, 103)))
        self.assertEqual((o.status, o.triggered_ms, o.net_ticks), (ev.NOT_FILLED, 2000, 0.0))
        missed = evaluate(book((900, 100), (2000, 108), (3000, 150), (12_000, 103)), BUY, A, stop_market=True)
        self.assertEqual((missed.status, missed.gross_ticks), (ev.TARGET, 15.0))

    def test_expiry_is_the_first_moment_without_the_order(self):
        at_limit = lambda ms: book((900, 100), (2000, 108), (ms, 103), (20_000, 90))
        self.assertEqual(self.both(at_limit(9999)).status, ev.STOP)
        self.assertEqual(self.both(at_limit(10_000)).status, ev.NOT_FILLED)
        self.assertEqual(self.both(book((900, 100), (10_000, 108), (11_000, 103))).status, ev.NOT_TRIGGERED)

    def test_the_way_to_the_server(self):
        quotes = book((900, 100), (1100, 108), (2000, 103), (3000, 90), (11_000, 90))
        self.assertEqual(self.both(quotes).status, ev.REFUSED)  # the trigger is reached when the order arrives
        self.assertEqual(self.both(quotes, a=replace(A, latency_ms=99)).status, ev.STOP)
        self.assertEqual(self.both(book((900, 100), (2000, 90)), a=replace(A, latency_ms=9000)).status, ev.REFUSED)
        self.assertEqual(self.both(book((1200, 100), (20_000, 90))).status, ev.REFUSED)  # no quote yet
        near = book((900, 100), (20_000, 90))
        self.assertEqual(self.both(near, a=replace(A, min_distance_ticks=8)).status, ev.NOT_TRIGGERED)
        self.assertEqual(self.both(near, a=replace(A, min_distance_ticks=8.1)).status, ev.REFUSED)

    def test_end_of_the_data(self):
        self.assertEqual(self.both(book((900, 100), (2000, 108))).status, ev.UNKNOWN)
        o = self.both(book((900, 100), (2000, 108), (3000, 103), (4000, 107)))
        self.assertEqual((o.status, o.gross_ticks), (ev.DATA_END, 2.0))

    def test_orders_the_product_would_refuse(self):
        quotes = book((900, 100), (2000, 108))
        for change in (dict(limit=110.0), dict(limit=115.0), dict(stop_loss=105.0), dict(take_profit=104.0),
                       dict(valid_until_ms=1000), dict(valid_until_ms=301_001), dict(side=2)):
            with self.assertRaises(ValueError):
                evaluate(quotes, replace(BUY, **change), A)

    def test_bad_quotes(self):
        for rows in ([(2, 1), (1, 1)], [(1, 0)], [(1, math.nan)]):
            with self.assertRaises(ValueError):
                book(*rows)
        with self.assertRaises(ValueError):
            Quotes([1], [2.0], [1.0]).check()


class Properties(unittest.TestCase):
    def walk(self, seed, n=4000):
        rng, price, rows = random.Random(seed), 1000, []
        for i in range(n):
            price += rng.choice((-1, 1))
            rows.append((i * 1000, price))
        return book(*rows)

    def orders(self, quotes, every=40):
        out = []
        for i in range(10, len(quotes.ms) - 1, every):
            side, d = (0, 1) if (i // every) % 2 else (1, -1)
            p = quotes.ask[i] if d > 0 else quotes.bid[i]
            out.append(Order(quotes.ms[i], side, p + 4 * d, p + 1 * d, p - 9 * d, p + 11 * d, quotes.ms[i] + 300_000))
        return out

    def test_the_future_changes_nothing_that_is_already_over(self):
        quotes = self.walk(3)
        cut = len(quotes.ms) // 2
        early = Quotes(quotes.ms[:cut], quotes.bid[:cut], quotes.ask[:cut])
        same = 0
        for order in self.orders(quotes):
            full = evaluate(quotes, order, A)
            if full.ended_ms < quotes.ms[cut - 1] and order.valid_until_ms < quotes.ms[cut - 1]:
                self.assertEqual(evaluate(early, order, A), full)
                same += 1
        self.assertGreater(same, 25)

    def test_without_an_edge_the_result_is_the_cost(self):
        """Random walk: entry and exit together pay the spread (2), nothing else."""
        gross = []
        for seed in range(40):
            quotes = self.walk(seed)
            gross += [o.gross_ticks for o in (evaluate(quotes, x, A) for x in self.orders(quotes))
                      if o.status in (ev.STOP, ev.TARGET)]
        error = (sum((g + 2) ** 2 for g in gross) / len(gross)) ** 0.5 / len(gross) ** 0.5
        self.assertGreater(len(gross), 2000)
        self.assertLess(abs(sum(gross) / len(gross) + 2), 4 * error)

    def test_one_order_or_position_at_a_time(self):
        quotes = self.walk(5)
        orders = self.orders(quotes)
        outcomes, skipped = ev.run(quotes, list(reversed(orders)), A)
        self.assertEqual(len(outcomes) + skipped, len(orders))
        self.assertGreater(skipped, 0)
        for one, following in zip(outcomes, outcomes[1:]):
            self.assertGreater(following.order.signal_ms, one.ended_ms)
        total = ev.summary(outcomes, skipped)
        self.assertEqual(sum(total[s] for s in (ev.REFUSED, ev.NOT_TRIGGERED, ev.NOT_FILLED, ev.STOP, ev.TARGET, ev.DATA_END, ev.UNKNOWN)), total["orders"])


class Statistics(unittest.TestCase):
    def test_trades_needed_is_the_table_of_the_specification(self):
        values = [1.0, -1.0] * 5000
        for ratio, needed in ((0.30, 69), (0.20, 155), (0.10, 618), (0.05, 2473)):
            self.assertAlmostEqual(ev.trades_needed([v + ratio for v in values]), needed, delta=1)
        self.assertEqual(ev.trades_needed([-1.0, 0.5]), math.inf)

    def test_cap_chance(self):
        self.assertEqual(ev.cap_chance([-1.0] * 9), 0.0)     # 18%
        self.assertEqual(ev.cap_chance([-1.0] * 10), 1.0)    # 20% is the cap
        self.assertEqual(ev.cap_chance([1.0] * 50), 0.0)
        self.assertGreater(ev.cap_chance([1.0, -1.0] * 100), 0.3)

    def test_interval_uses_days_not_trades(self):
        trade = lambda day, value: ev.Outcome(ev.STOP, BUY, filled_ms=day * ev.DAY_MS + 1, net_ticks=value)
        self.assertEqual(ev.day_interval([trade(1, 5.0)] * 100), (-math.inf, math.inf))
        low, high = ev.day_interval([trade(d, 1.0 if d % 2 else -1.0) for d in range(10) for _ in range(100)])
        self.assertLess(low, -0.3)
        self.assertGreater(high, 0.3)


if __name__ == "__main__":
    unittest.main()
