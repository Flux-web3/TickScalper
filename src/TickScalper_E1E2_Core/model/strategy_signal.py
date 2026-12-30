"""Reference model of STR1_StrategySignal.mqh: signal id and signal gate.

Pure calculation, no order, no file, no account. `vectors()` produces the
scenario list both versions must answer identically; it is written to
MQL5/Include/STR1/Execution/STR1_StrategySignalVectors.mqh by

    python3 model/strategy_signal.py --write
"""
from __future__ import annotations

import math
import pathlib
import random
import re
import sys
from dataclasses import dataclass, replace

MAX_LIFETIME_MS = 300_000
CLOCK_RESOLUTION_MS = 1000  # the server time has whole seconds, quotes have ms
GRID_TOLERANCE = 1e-5       # in ticks
VECTOR_FILE = pathlib.Path(__file__).resolve().parents[1] / \
    "MQL5/Include/STR1/Execution/STR1_StrategySignalVectors.mqh"


def hash64(text: str) -> int:
    """Same as STR1_Hash64: identity only, not a security control."""
    value = 1469598103934665603
    for char in text:
        value = ((value ^ ord(char)) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return value


def signal_id(strategy_id: str, version: str, symbol: str, side: int, cause_ms: int) -> str:
    return "SG%016X" % hash64(f"SG1|{strategy_id}|{version}|{symbol}|{side}|{cause_ms}")


def safe(text: str, low: int, high: int) -> bool:
    return low <= len(text) <= high and re.fullmatch(r"[0-9A-Za-z_.\-]+", text) is not None


@dataclass(frozen=True)
class Signal:
    strategy_id: str
    strategy_version: str
    signal_id: str
    symbol: str
    side: int          # 0 buy, 1 sell
    cause_ms: int      # time of the bar (open) or tick that caused it
    signal_ms: int     # newest data used
    valid_until_ms: int
    trigger: float
    limit: float
    stop_loss: float
    take_profit: float


def geometry(side: int, trigger: float, limit: float, stop: float, target: float) -> str:
    prices = (trigger, limit, stop, target)
    if not all(math.isfinite(p) for p in prices) or min(prices[:3]) <= 0 or target < 0 or side not in (0, 1):
        return "STATIC_GEOMETRY_PRICE_MISSING_OR_INVALID"
    d = 1.0 if side == 0 else -1.0
    if (trigger - limit) * d <= 0:
        return "STATIC_GEOMETRY_TRIGGER_ON_WRONG_SIDE_OF_LIMIT"
    if (limit - stop) * d <= 0:
        return "STATIC_GEOMETRY_STOP_LOSS_ON_WRONG_SIDE_OF_LIMIT"
    if target > 0 and (target - limit) * d <= 0:
        return "STATIC_GEOMETRY_TAKE_PROFIT_ON_WRONG_SIDE_OF_LIMIT"
    return ""


class SignalGate:
    def __init__(self):
        self.configured = False
        self.started = False

    def configure(self, strategy_id, version, symbol, tick, max_quote_age_ms, max_gap_ms, warmup_ms) -> bool:
        self.started = False
        self.configured = (safe(strategy_id, 3, 32) and safe(version, 1, 24) and safe(symbol, 3, 32)
                           and math.isfinite(tick) and tick > 0 and 1000 <= max_quote_age_ms <= 30_000
                           and max_gap_ms > 0 and warmup_ms >= 0)
        self.approved = (strategy_id, version, symbol)
        self.tick, self.max_age, self.max_gap, self.warmup = tick, max_quote_age_ms, max_gap_ms, warmup_ms
        return self.configured

    def start(self, now_ms: int) -> bool:
        if not self.configured or now_ms <= 0 or self.started:
            return False
        self.started = True
        self.ready_from = now_ms  # history is loaded; older causes are never traded
        self.last_quote = 0
        self.last_cause = 0
        self.used = set()         # ids of the newest cause time only
        return True

    def on_quote(self, quote_ms: int) -> None:
        if not self.started or quote_ms <= 0:
            return
        if self.last_quote > 0 and (quote_ms < self.last_quote or quote_ms - self.last_quote > self.max_gap):
            self.ready_from = max(self.ready_from, quote_ms + self.warmup)
        self.last_quote = quote_ms

    def _on_grid(self, price: float) -> bool:
        steps = price / self.tick
        return abs(steps - math.floor(steps + 0.5)) <= GRID_TOLERANCE

    def _verdict(self, s: Signal, bid: float, ask: float, quote_ms: int, now_ms: int) -> str:
        problem = geometry(s.side, s.trigger, s.limit, s.stop_loss, s.take_profit)
        if problem:
            return problem
        if not all(self._on_grid(p) for p in (s.trigger, s.limit, s.stop_loss, s.take_profit)):
            return "PRICE_NOT_ON_TICK_GRID"
        if (s.cause_ms <= 0 or s.signal_ms < s.cause_ms or s.valid_until_ms <= s.signal_ms
                or s.valid_until_ms - s.signal_ms > MAX_LIFETIME_MS or s.valid_until_ms % 1000):
            return "SIGNAL_TIMES_INVALID"
        if now_ms <= 0 or s.signal_ms >= now_ms + CLOCK_RESOLUTION_MS:
            return "SIGNAL_FROM_THE_FUTURE"
        if now_ms >= s.valid_until_ms:
            return "SIGNAL_EXPIRED"
        if not (math.isfinite(bid) and math.isfinite(ask) and 0 < bid <= ask) or quote_ms <= 0:
            return "QUOTE_INVALID"
        if quote_ms >= now_ms + CLOCK_RESOLUTION_MS or now_ms - quote_ms > self.max_age:
            return "QUOTE_NOT_FRESH"
        if (ask >= s.trigger) if s.side == 0 else (bid <= s.trigger):
            return "TRIGGER_ALREADY_REACHED"
        if s.cause_ms < self.ready_from:
            return "DATA_BEFORE_START_OR_WARMUP"
        return ""

    def accept(self, s: Signal, bid: float, ask: float, quote_ms: int, now_ms: int) -> str:
        """'' or the reason. Every answer uses the signal up."""
        if not self.started:
            return "GATE_NOT_STARTED"
        if (s.strategy_id, s.strategy_version, s.symbol) != self.approved:
            return "STRATEGY_NOT_APPROVED"
        if s.signal_id != signal_id(s.strategy_id, s.strategy_version, s.symbol, s.side, s.cause_ms):
            return "SIGNAL_ID_MISMATCH"
        self.on_quote(quote_ms)
        reason = self._verdict(s, bid, ask, quote_ms, now_ms)
        if not reason:
            if s.cause_ms < self.last_cause:
                reason = "SIGNAL_OLDER_THAN_LAST"
            elif s.cause_ms == self.last_cause and s.signal_id in self.used:
                reason = "DUPLICATE_SIGNAL"
        if s.cause_ms > self.last_cause:
            self.last_cause, self.used = s.cause_ms, set()
        if s.cause_ms == self.last_cause:
            self.used.add(s.signal_id)
        return reason


# --------------------------------------------------------------------- vectors
T0 = 1_798_600_000_000


def _signal(side=0, cause=T0 + 60_000, **change) -> Signal:
    base = dict(strategy_id="TEST_STRATEGY", strategy_version="1.0.0", symbol="EURUSD", side=side,
                cause_ms=cause, signal_ms=cause + 500, valid_until_ms=(cause // 1000) * 1000 + 300_000,
                trigger=1.10050, limit=1.10030, stop_loss=1.09930, take_profit=1.10230)
    if side == 1:
        base.update(trigger=1.09950, limit=1.09970, stop_loss=1.10070, take_profit=1.09770)
    base.update(change)
    identity = signal_id(base["strategy_id"], base["strategy_version"], base["symbol"], base["side"], base["cause_ms"])
    base.setdefault("signal_id", identity)
    return Signal(**base)


def vectors() -> list[str]:
    """Scenario lines. C configure, S start, Q quote, A accept; last field = expected answer."""
    lines: list[str] = []
    gate = SignalGate()

    def configure(sid="TEST_STRATEGY", ver="1.0.0", sym="EURUSD", tick=0.00001, age=5000, gap=30_000, warm=120_000):
        ok = gate.configure(sid, ver, sym, tick, age, gap, warm)
        lines.append(f"C|{sid}|{ver}|{sym}|{tick:.5f}|{age}|{gap}|{warm}|{int(ok)}")

    def start(now=T0):
        lines.append(f"S|{now}|{int(gate.start(now))}")

    def quote(at):
        gate.on_quote(at)
        lines.append(f"Q|{at}|1")

    def accept(s: Signal, bid=1.10000, ask=1.10010, at=None, now=None):
        at = s.signal_ms if at is None else at
        now = (max(at, s.signal_ms) // 1000) * 1000 + 1000 if now is None else now
        answer = gate.accept(s, bid, ask, at, now)
        lines.append("A|" + "|".join([s.strategy_id, s.strategy_version, s.signal_id, s.symbol, str(s.side),
                                      str(s.cause_ms), str(s.signal_ms), str(s.valid_until_ms)]
                                     + ["%.6f" % p for p in (s.trigger, s.limit, s.stop_loss, s.take_profit, bid, ask)]
                                     + [str(at), str(now), answer]))

    def fresh():
        configure()
        start()

    # refused configuration and use before start
    accept_before = _signal()
    configure(sid="AB"); start(); accept(accept_before)
    configure(tick=0.0); configure(age=999); configure(age=30_001); configure(gap=0); configure(warm=-1)
    configure(ver="1 0")
    configure(); accept(accept_before); start(0); start(); start()
    # both sides of one bar, each once; then an older bar
    fresh(); accept(_signal()); accept(_signal()); accept(_signal(1)); accept(_signal(1))
    accept(_signal(cause=T0 + 59_000)); accept(_signal(cause=T0 + 61_000))
    # each check alone, and the refused signal is used up
    s = _signal()
    singles = [
        dict(strategy_id="OTHER_STRATEGY"), dict(strategy_version="1.0.1"), dict(symbol="XAUUSD"),
        dict(signal_id="SG0000000000000000"), dict(side=2), dict(trigger=1.10030), dict(trigger=1.10020),
        dict(stop_loss=1.10030), dict(take_profit=1.10030), dict(take_profit=0.0), dict(trigger=0.0),
        dict(stop_loss=-1.0), dict(take_profit=-1.0), dict(trigger=1.100505), dict(limit=1.100295),
        dict(stop_loss=1.099301), dict(take_profit=1.102301), dict(cause_ms=0), dict(signal_ms=s.cause_ms - 1),
        dict(valid_until_ms=s.signal_ms), dict(valid_until_ms=s.valid_until_ms + 1000),
        dict(valid_until_ms=s.valid_until_ms - 1), dict(cause_ms=T0 - 1, signal_ms=T0 + 60_500),
        dict(cause_ms=T0, signal_ms=T0 + 60_500)]
    for change in singles:
        fresh(); bad = _signal(**change)
        accept(bad, at=T0 + 60_500, now=T0 + 61_000)
        accept(replace(s, signal_id=bad.signal_id) if "signal_id" in change else s, at=T0 + 60_500, now=T0 + 61_000)
    # time and quote limits, one step to each side
    for at, now in [(60_500, 59_500), (60_500, 59_501), (60_500, 60_000), (355_500, 359_999), (355_500, 360_000),
                    (56_000, 61_000), (55_999, 61_000), (62_000, 61_000), (61_999, 61_000), (0, 61_000)]:
        fresh(); accept(s, at=T0 + at if at else 0, now=T0 + now)
    for bid, ask in [(0.0, 1.1), (1.1001, 1.1), (1.1, 1.1), (1.1004, 1.10049), (1.1004, 1.1005), (1.1005, 1.1006)]:
        fresh(); accept(s, bid, ask)
    for bid, ask in [(1.09951, 1.1), (1.0995, 1.1), (1.099, 1.0991)]:
        fresh(); accept(_signal(1), bid, ask)
    # gaps in the data: warm-up again
    for second in (30_000, 30_001):
        fresh(); quote(T0 + 1000); quote(T0 + 1000 + second)
        accept(_signal(cause=T0 + 40_000))
        for at in range(T0 + 60_000, T0 + 160_000, 25_000):
            quote(at)
        accept(_signal(cause=T0 + 151_000)); accept(_signal(cause=T0 + 151_001)); accept(_signal(cause=T0 + 155_000))
    fresh(); quote(T0 + 50_000); quote(T0 + 49_999); accept(s)
    # a cause in the future blocks everything older: such a strategy is broken
    fresh(); accept(_signal(cause=T0 + 900_000), at=T0 + 60_500, now=T0 + 61_000); accept(s)

    # seeded random walk through the same rules
    rng = random.Random(20261230)
    pick = lambda options: options[int(rng.random() * len(options))]
    fresh()
    clock = T0
    for number in range(400):
        if number % 40 == 39:
            fresh(); clock = T0
        clock += int(rng.random() * pick([500, 5000, 20_000, 45_000]))
        if rng.random() < 0.3:
            quote(clock); continue
        change = {}
        if rng.random() < 0.35:
            change = pick([dict(trigger=1.1003), dict(limit=1.100301), dict(strategy_version="2"),
                           dict(stop_loss=1.2), dict(take_profit=0.0), dict(signal_ms=clock + 5000),
                           dict(valid_until_ms=clock + 400_000)])
        cause = max(1, (clock - int(rng.random() * 90_000)) // 15_000 * 15_000)
        one = _signal(pick([0, 0, 1]), cause, **{"signal_ms": max(cause, clock - int(rng.random() * 900)), **change})
        accept(one, *pick([(1.1, 1.1001), (1.1, 1.1001), (1.1, 1.1001), (1.1006, 1.1007)]),
               at=clock - int(rng.random() * pick([1000, 1000, 8000])), now=(clock // 1000) * 1000 + pick([0, 1000]))
    return lines


def vector_file_text() -> str:
    rows = vectors()
    body = "\n".join(f'   "{row}"' + ("," if i + 1 < len(rows) else "") for i, row in enumerate(rows))
    return ("// Written by model/strategy_signal.py --write. Do not edit. TEST ONLY.\n"
            "// The expected answers are those of the Python reference model.\n"
            "#ifdef STR1_FAULT_INJECTION\n"
            f"#define STR1_SIGNAL_VECTORS {len(rows)}\n"
            "const string g_str1_signal_vectors[]=\n  {\n" + body + "\n  };\n#endif\n")


if __name__ == "__main__":
    if sys.argv[1:] != ["--write"]:
        sys.exit("usage: strategy_signal.py --write")
    VECTOR_FILE.write_text(vector_file_text(), encoding="utf-8", newline="\n")
    print(f"{VECTOR_FILE.name}: {len(vectors())} vectors")
