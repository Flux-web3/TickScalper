"""Unit tests for tools/latency_report.py (offline; no terminal needed)."""
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import latency_report as LR  # noqa: E402

HEADER = ("local_time,server_time,symbol,strategy,intent_id,event,outcome,side,detail,retcode,"
          "tick_to_signal_us,signal_to_send_us,order_check_us,order_send_us,send_to_visible_us,"
          "request_price,fill_price,slippage_ticks,spread_ticks,requested_volume,filled_volume").split(",")


def row(**kw):
    r = {k: "0" for k in HEADER}
    r.update({"strategy": "STR1", "event": "ENTRY", "outcome": "FILLED",
              "requested_volume": "0.01", "filled_volume": "0.01", "fill_price": "1.1"})
    r.update({k: str(v) for k, v in kw.items()})
    return r


class LatencyReportTests(unittest.TestCase):
    def test_percentiles_rates_and_partials(self):
        rows = [row(order_send_us=v) for v in range(100, 1100, 100)]
        rows.append(row(outcome="NOT_CONFIRMED", order_send_us=5000, fill_price=0))
        rows.append(row(filled_volume="0.005", slippage_ticks="2"))
        s = LR.summarise(rows)["STR1/ENTRY"]
        self.assertEqual(s["attempts"], 12)
        self.assertAlmostEqual(s["not_ok_rate"], 1 / 12)
        self.assertAlmostEqual(s["partial_fill_rate"], 1 / 11)
        self.assertEqual(s["order_send_us"]["n"], 11)
        self.assertEqual(s["order_send_us"]["p50"], 600)
        self.assertEqual(s["slippage_ticks"]["n"], 11)

    def test_percentile_edges(self):
        self.assertIsNone(LR.pct([], .5))
        self.assertEqual(LR.pct([7], .99), 7)
        self.assertEqual(LR.pct([0, 10], .5), 5)


if __name__ == "__main__":
    unittest.main()
