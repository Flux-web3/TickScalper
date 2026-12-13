#!/usr/bin/env python3
"""Summarise the EA's per-trade execution latency CSV(s) from a Tickmill DEMO run.

Input: one or more files from <MT5 data folder>/MQL5/Files/TickScalper/Latency/*.csv
Output: per strategy and event (ENTRY/EXIT): attempts, outcome counts, rejection/unknown
and partial-fill rates, p50/p90/p99 of every timing column, and slippage statistics.

These are DEMO measurements of this terminal's environment only; they are not
evidence of live-account latency or fills.
"""
import csv
import sys
from collections import defaultdict

TIMING = ("tick_to_signal_us", "signal_to_send_us", "order_check_us",
          "order_send_us", "send_to_visible_us")


def pct(values, q):
    if not values:
        return None
    v = sorted(values)
    k = (len(v) - 1) * q
    lo = int(k)
    hi = min(lo + 1, len(v) - 1)
    return v[lo] + (v[hi] - v[lo]) * (k - lo)


def summarise(rows):
    groups = defaultdict(list)
    for r in rows:
        groups[(r["strategy"], r["event"])].append(r)
    out = {}
    for key, rs in sorted(groups.items()):
        outcomes = defaultdict(int)
        for r in rs:
            outcomes[r["outcome"]] += 1
        ok = [r for r in rs if r["outcome"] in ("FILLED", "ACCEPTED")]
        partial = [r for r in ok if float(r["filled_volume"] or 0) > 0
                   and float(r["filled_volume"]) < float(r["requested_volume"] or 0) - 1e-9]
        s = {"attempts": len(rs), "outcomes": dict(outcomes),
             "not_ok_rate": 1 - len(ok) / len(rs),
             "partial_fill_rate": (len(partial) / len(ok)) if ok else None}
        for col in TIMING:
            vals = [int(r[col]) for r in rs if r[col] not in ("", "0")]
            s[col] = {"n": len(vals), "p50": pct(vals, .5), "p90": pct(vals, .9), "p99": pct(vals, .99)}
        slip = [float(r["slippage_ticks"]) for r in ok if float(r["fill_price"] or 0) > 0]
        s["slippage_ticks"] = {"n": len(slip), "mean": (sum(slip) / len(slip)) if slip else None,
                               "p50": pct(slip, .5), "p90": pct(slip, .9)}
        out["%s/%s" % key] = s
    return out


def load(paths):
    rows = []
    for p in paths:
        with open(p, newline="", encoding="ascii", errors="replace") as f:
            rows.extend(csv.DictReader(f))
    return rows


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    import json
    print(json.dumps(summarise(load(argv[1:])), indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
