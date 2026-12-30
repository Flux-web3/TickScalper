"""The measurement of PROTOCOL.md. Needs numpy to read the cached quotes only."""
import bisect
import json
import statistics
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parents[3] / "src/TickScalper_E1E2_Core/model"))
import stop_limit_evaluation as ev  # noqa: E402

TICK = {"EURUSD": 0.00001, "XAUUSD": 0.01}
FIVE = 300_000


def days(folder, symbol):
    z = np.load(Path(folder) / f"{symbol}.npz")
    for day in np.unique(z["t"] // ev.DAY_MS):
        pick = z["t"] // ev.DAY_MS == day
        yield int(day), ev.Quotes(z["t"][pick].tolist(), z["bid"][pick].tolist(), z["ask"][pick].tolist()).check()


def study(folder, symbol):
    tick = TICK[symbol]
    a = ev.Assumptions(tick=tick, latency_ms=150, commission_ticks=6.0)
    grid = lambda p: round(round(p / tick) * tick, 5)
    found, moves, count = {}, {}, 0
    for day, q in days(folder, symbol):
        count += 1
        mid = [(b + s) / 2 for b, s in zip(q.bid, q.ask)]
        for minute in range(7 * 60 + 10, 16 * 60 + 31, 10):
            now = day * ev.DAY_MS + minute * 60_000
            start, end = bisect.bisect_left(q.ms, now - FIVE), bisect.bisect_right(q.ms, now)
            if start == 0 or end - start < 2:
                continue
            window = mid[start:end]
            u, move = max(window) - min(window), window[-1] - window[0]
            if u < 4 * tick or move == 0:
                continue
            for rule in ("with", "against"):
                d = (1 if move > 0 else -1) * (1 if rule == "with" else -1)
                limit = grid(q.ask[end - 1] if d > 0 else q.bid[end - 1])
                trigger = grid(limit + d * max(tick, 0.25 * u))
                for k in (1, 2, 4):
                    order = ev.Order(now, 0 if d > 0 else 1, trigger, limit, grid(limit - d * k * u),
                                     grid(limit + d * k * u), now + FIVE)
                    real = ev.evaluate(q, order, a)
                    found.setdefault((rule, k), []).append((real, ev.evaluate(q, order, a, stop_market=True)))
                if real.triggered_ms and real.triggered_ms + FIVE <= q.ms[-1]:
                    at = lambda ms: mid[bisect.bisect_right(q.ms, ms) - 1]
                    moves.setdefault((rule, real.filled), []).append(
                        (real.triggered_ms, (at(real.triggered_ms + FIVE) - at(real.triggered_ms)) * d / tick))
    rows = []
    for (rule, k), pairs in found.items():
        real, market = [p[0] for p in pairs], [p[1] for p in pairs]
        s, m, n = ev.summary(real), ev.summary(market), len(real)
        gross = ev.day_interval([o for o in real if o.filled], lambda o: o.gross_ticks)
        rows.append({"symbol": symbol, "side": rule, "k": k, "days": count, "orders": n,
                     "refused": s[ev.REFUSED] / n, "triggered": sum(o.triggered_ms > 0 for o in real) / n,
                     "filled": s["filled"], "filled_share": s["filled"] / n, "day_end": s[ev.DATA_END],
                     "unknown": s[ev.UNKNOWN], "risk_ticks": statistics.median(o.risk_ticks for o in real),
                     "gross": s["gross_mean"], "gross_95": gross, "net": s["net_mean"],
                     "net_95": (s["net_low"], s["net_high"]), "mean_r": s["mean_r"],
                     "stop_market_fills": m["filled"], "stop_market_net": m["net_mean"],
                     "stop_market_net_95": (m["net_low"], m["net_high"])})
    after = []
    for (rule, filled), values in moves.items():
        low, high = ev.day_interval([ev.Outcome(ev.STOP, None, filled_ms=t, net_ticks=v) for t, v in values])
        after.append({"symbol": symbol, "side": rule, "filled": filled, "orders": len(values),
                      "mid_move": statistics.fmean(v for _, v in values), "mid_move_95": (low, high)})
    return rows, after


if __name__ == "__main__":
    with ProcessPoolExecutor(2) as pool:
        parts = list(pool.map(study, [sys.argv[1]] * 2, TICK))
    json.dump({"variants": sum((p[0] for p in parts), []), "after_trigger": sum((p[1] for p in parts), [])},
              sys.stdout, indent=1)
