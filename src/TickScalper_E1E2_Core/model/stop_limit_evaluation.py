"""Offline evaluation of Stop-Limit entries as this product can place them.

Standard library only. It answers "what would these orders have done on these
quotes", under the assumptions below. It is no broker and no evidence of one,
and a good number from it is a hypothesis, not a proven strategy.

Rules (Buy; Sell is the mirror image):
- The order reaches the server `latency_ms` after the signal. It is compared
  with the last quote at that moment: a trigger already reached is refused.
- A later quote with ask >= trigger activates it. A later quote (never the
  activating one) with ask <= limit fills it at the limit price: no price
  improvement is assumed, and being first in the queue is assumed.
- At `valid_until_ms` the order is gone, activated or not. Unfilled orders are
  counted, never dropped.
- Then only the server-side stop loss and take profit act; the product has no
  other exit. Stop loss: the bid of the first quote at or below it, so a gap is
  paid in full. Take profit: its own price.
- Full fills. Swap is not modelled: positions held past `overnight` are counted.
- One order or position at a time, as in the product; other signals are skipped.
"""
from __future__ import annotations

import bisect
import math
import random
import statistics
from dataclasses import dataclass

REFUSED, NOT_TRIGGERED, NOT_FILLED, STOP, TARGET, DATA_END, UNKNOWN = (
    "REFUSED_ON_ARRIVAL", "EXPIRED_NOT_TRIGGERED", "EXPIRED_NOT_FILLED", "STOP", "TARGET", "DATA_END",
    "DATA_ENDED_BEFORE_EXPIRY")
MAX_LIFETIME_MS = 300_000
DAY_MS = 86_400_000


@dataclass(frozen=True)
class Quotes:
    ms: list
    bid: list
    ask: list

    def __post_init__(self):
        if not self.ms or not len(self.ms) == len(self.bid) == len(self.ask):
            raise ValueError("quotes missing or of different length")

    def check(self):
        """Raises on data that would make every result meaningless."""
        if any(b < a for a, b in zip(self.ms, self.ms[1:])):
            raise ValueError("quote times run backwards")
        if any(not (0 < b <= a < math.inf) for b, a in zip(self.bid, self.ask)):
            raise ValueError("quote prices invalid or crossed")
        return self


@dataclass(frozen=True)
class Order:
    signal_ms: int
    side: int            # 0 buy, 1 sell
    trigger: float
    limit: float
    stop_loss: float
    take_profit: float   # 0: none
    valid_until_ms: int


@dataclass(frozen=True)
class Assumptions:
    tick: float
    latency_ms: int
    commission_ticks: float         # both sides together
    stop_slippage_ticks: float = 0.0
    min_distance_ticks: float = 0.0  # broker's minimum distance at arrival, if known


@dataclass(frozen=True)
class Outcome:
    status: str
    order: Order
    triggered_ms: int = 0
    filled_ms: int = 0
    ended_ms: int = 0
    gross_ticks: float = 0.0   # after spread, before commission and slippage
    net_ticks: float = 0.0
    risk_ticks: float = 0.0    # planned: limit to stop loss

    @property
    def filled(self):
        return self.status in (STOP, TARGET, DATA_END)

    @property
    def r(self):
        return self.net_ticks / self.risk_ticks if self.risk_ticks else 0.0


def evaluate(quotes: Quotes, order: Order, a: Assumptions, *, stop_market: bool = False) -> Outcome:
    """`stop_market` fills at the activating quote instead. The product cannot do
    this; it exists only to measure what waiting for the return to the limit costs."""
    d = 1 if order.side == 0 else -1
    if order.side not in (0, 1) or not (order.trigger - order.limit) * d > 0 \
            or not (order.limit - order.stop_loss) * d > 0 \
            or (order.take_profit and not (order.take_profit - order.limit) * d > 0) \
            or not 0 < order.valid_until_ms - order.signal_ms <= MAX_LIFETIME_MS:
        raise ValueError("order the product would not place")
    ms, enter, leave = quotes.ms, quotes.ask, quotes.bid
    if d < 0:
        enter, leave = leave, enter
    arrival = order.signal_ms + a.latency_ms
    risk = abs(order.limit - order.stop_loss) / a.tick
    i = bisect.bisect_right(ms, arrival)      # quotes[i-1] is the newest at arrival
    distance = (order.trigger - enter[i - 1]) * d if i else 0.0
    if arrival >= order.valid_until_ms or distance <= 0 or distance < a.min_distance_ticks * a.tick:
        return Outcome(REFUSED, order, ended_ms=arrival, risk_ticks=risk)
    n, triggered = len(ms), 0
    while i < n and ms[i] < order.valid_until_ms:
        if not triggered:
            if (enter[i] - order.trigger) * d >= 0:
                triggered = ms[i]
                if stop_market:
                    price = enter[i]
                    break
        elif (order.limit - enter[i]) * d >= 0:
            price = order.limit
            break
        i += 1
    else:
        status = UNKNOWN if i == n else NOT_FILLED if triggered else NOT_TRIGGERED
        return Outcome(status, order, triggered, ended_ms=order.valid_until_ms, risk_ticks=risk)
    filled = ms[i]
    status, slip = DATA_END, 0.0
    while i < n:                              # the filling quote can already be below the stop
        if (order.stop_loss - leave[i]) * d >= 0:
            status, out, slip = STOP, leave[i], a.stop_slippage_ticks
            break
        if order.take_profit and (leave[i] - order.take_profit) * d >= 0:
            status, out = TARGET, order.take_profit
            break
        i += 1
    else:
        i, out = n - 1, leave[-1]
    gross = (out - price) * d / a.tick
    return Outcome(status, order, triggered, filled, ms[i], gross, gross - a.commission_ticks - slip, risk)


def run(quotes: Quotes, orders: list, a: Assumptions) -> tuple[list, int]:
    """Orders in time order, one at a time. Returns outcomes and skipped signals."""
    outcomes, skipped, busy_until = [], 0, -1
    for order in sorted(orders, key=lambda o: o.signal_ms):
        if order.signal_ms <= busy_until:
            skipped += 1
            continue
        outcomes.append(evaluate(quotes, order, a))
        busy_until = outcomes[-1].ended_ms
    return outcomes, skipped


def day_interval(outcomes: list, value=lambda o: o.net_ticks, *, rounds=2000, seed=1) -> tuple[float, float]:
    """95% interval of the mean, resampling whole days: trades of a day are not independent."""
    days: dict = {}
    for o in outcomes:
        days.setdefault(o.filled_ms // DAY_MS, []).append(value(o))
    if len(days) < 2:
        return (-math.inf, math.inf)
    groups = [(sum(v), len(v)) for v in days.values()]
    rng, means = random.Random(seed), []
    for _ in range(rounds):
        picked = rng.choices(groups, k=len(groups))
        means.append(sum(p[0] for p in picked) / sum(p[1] for p in picked))
    means.sort()
    return means[int(rounds * 0.025)], means[int(rounds * 0.975) - 1]


def trades_needed(values: list) -> float:
    """SI section 9: one-sided 5% error, 80% chance. Infinite if the average is not above zero."""
    mean = statistics.fmean(values)
    return math.inf if mean <= 0 else math.ceil(6.18 * statistics.variance(values) / mean ** 2)


def cap_chance(r_values: list, *, risk_percent=2.0, cap_percent=20.0, trades=None, rounds=2000, seed=1) -> float:
    """Share of random series (trades drawn with replacement) in which the summed loss reaches the
    chart's cap. Fixed risk of the starting balance; floating loss is not seen."""
    if not r_values:
        return 0.0
    rng, hits, count = random.Random(seed), 0, trades or len(r_values)
    for _ in range(rounds):
        total = 0.0
        for r in rng.choices(r_values, k=count):
            total += r * risk_percent
            if total <= -cap_percent:
                hits += 1
                break
    return hits / rounds


def summary(outcomes: list, skipped: int = 0) -> dict:
    count = {s: sum(o.status == s for o in outcomes) for s in
             (REFUSED, NOT_TRIGGERED, NOT_FILLED, STOP, TARGET, DATA_END, UNKNOWN)}
    done = [o for o in outcomes if o.filled]
    result = {"orders": len(outcomes), "skipped_busy": skipped, **count, "filled": len(done),
              "overnight": sum(o.ended_ms // DAY_MS > o.filled_ms // DAY_MS for o in done)}
    if len(done) >= 2:
        net = [o.net_ticks for o in done]
        low, high = day_interval(done)
        result.update(gross_mean=statistics.fmean(o.gross_ticks for o in done), net_mean=statistics.fmean(net),
                      net_low=low, net_high=high, mean_r=statistics.fmean(o.r for o in done),
                      trades_needed=trades_needed([o.r for o in done]), cap_chance=cap_chance([o.r for o in done]))
    return result
