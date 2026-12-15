import unittest
from hft_study.run_sessions import merge_consistent_ranges, subwindow_clock


def ent(b, ok=True, share=0.6, net=1.0):
    sp = {s: {"net_mean_ticks": net} for s in ("DEV", "VAL", "TEST")}
    return {"symbol": "EURUSD", "family": "F", "config": "c", "session": "LDN_OPEN",
            "subwindow": f"b{b}", "bucket": b, "consistent": ok, "min_week_positive_share": share, "splits": sp}


class TimeRanges(unittest.TestCase):
    def test_clock_dst(self):
        c = subwindow_clock("LDN_OPEN", 0, 1)
        self.assertEqual(c["local"], "08:00-09:00 London")
        self.assertEqual(c["utc_winter"], "08:00-09:00 UTC")
        self.assertEqual(c["utc_summer"], "07:00-08:00 UTC")

    def test_merge_adjacent_only_consistent(self):
        r = merge_consistent_ranges([ent(0, share=0.7), ent(1, share=0.5, net=0.4), ent(2, ok=False), ent(4)])
        self.assertEqual([x["buckets"] for x in r], [[4, 4], [0, 1]])
        merged = next(x for x in r if x["buckets"] == [0, 1])
        self.assertEqual(merged["min_week_positive_share"], 0.5)   # weakest member
        self.assertEqual(merged["min_split_net_mean_ticks"], 0.4)
        self.assertEqual(merged["clock"]["local"], "08:00-09:00 London")


if __name__ == "__main__":
    unittest.main()
