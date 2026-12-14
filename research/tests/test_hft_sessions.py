"""Amendment A4: session calendar, labelling and statistics (synthetic data only)."""
import datetime as dt
import lzma
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from hft_study import sessions as SS  # noqa: E402
from hft_study import run_sessions as RS  # noqa: E402
from hft_study.data import REC  # noqa: E402

UTC = dt.timezone.utc


def utc(y, m, d, h, mi=0):
    return dt.datetime(y, m, d, h, mi, tzinfo=UTC)


class CalendarTests(unittest.TestCase):
    def test_dst_handled_per_zone(self):
        # US-only DST week: London still on GMT, NY on EDT -> overlap 12:00-17:00 UTC
        w = {x.session: x for x in SS.windows_for(dt.date(2026, 3, 11))}
        self.assertEqual((w["LDN_NY_OVERLAP"].start_utc, w["LDN_NY_OVERLAP"].end_utc),
                         (utc(2026, 3, 11, 12), utc(2026, 3, 11, 17)))
        self.assertEqual(w["LDN_OPEN"].start_utc, utc(2026, 3, 11, 8))
        # summer: both on DST -> 12:00-16:00 UTC; London open 07:00 UTC
        w = {x.session: x for x in SS.windows_for(dt.date(2026, 6, 10))}
        self.assertEqual((w["LDN_NY_OVERLAP"].start_utc, w["LDN_NY_OVERLAP"].end_utc),
                         (utc(2026, 6, 10, 12), utc(2026, 6, 10, 16)))
        self.assertEqual(w["LDN_OPEN"].start_utc, utc(2026, 6, 10, 7))
        self.assertEqual(w["NY_LATE"].end_utc, utc(2026, 6, 10, 18))
        # winter: 13:00-17:00 UTC; Tokyo never shifts (09:00 JST = 00:00 UTC)
        w = {x.session: x for x in SS.windows_for(dt.date(2026, 12, 2))}
        self.assertEqual((w["LDN_NY_OVERLAP"].start_utc, w["LDN_NY_OVERLAP"].end_utc),
                         (utc(2026, 12, 2, 13), utc(2026, 12, 2, 17)))
        self.assertEqual(w["TOKYO"].start_utc, utc(2026, 12, 2, 0))

    def test_fx_day_rolls_at_1700_new_york(self):
        self.assertEqual(SS.fx_day(utc(2026, 6, 9, 20, 59)), dt.date(2026, 6, 9))   # 16:59 EDT
        self.assertEqual(SS.fx_day(utc(2026, 6, 9, 21, 0)), dt.date(2026, 6, 10))   # 17:00 EDT
        # every window of a date belongs to that FX day (incl. Tokyo at 00:00 UTC)
        for d in (dt.date(2026, 3, 11), dt.date(2026, 6, 10), dt.date(2026, 12, 2)):
            for w in SS.windows_for(d):
                self.assertEqual(SS.fx_day(w.start_utc), d)
                self.assertEqual(SS.fx_day(w.end_utc - dt.timedelta(seconds=1)), d)

    def test_splits_are_fresh_and_disjoint(self):
        allday = [d for v in SS.SPLITS.values() for d in v]
        self.assertEqual(len(allday), len(set(allday)))
        old = (dt.date(2026, 10, 5), dt.date(2026, 11, 27))   # A1-A3 sample
        self.assertFalse(any(old[0] <= d <= old[1] for d in allday))


def write_bi5(path: Path, ms_offsets, bid, ask, scale=1e5):
    rec = np.zeros(len(ms_offsets), dtype=REC)
    rec["ms"] = ms_offsets; rec["bid"] = np.round(np.asarray(bid) * scale); rec["ask"] = np.round(np.asarray(ask) * scale)
    path.write_bytes(lzma.compress(rec.tobytes(), format=lzma.FORMAT_ALONE))


class LoaderTests(unittest.TestCase):
    def test_segments_split_on_gaps_and_missing_hour_excludes_window(self):
        d = dt.date(2026, 3, 3)
        hours = SS.download_hours_utc(d)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp); (root / "EURUSD").mkdir()
            skip = utc(2026, 3, 3, 9)                         # inside LDN_OPEN 08-11 UTC
            for k, h in enumerate(hours):
                if h == skip:
                    continue
                write_bi5(root / "EURUSD" / f"{h:%Y%m%d_%H}.bi5", [0, 1000], [1.1 + k * 1e-5, 1.1 + k * 2e-5],
                          [1.1001 + k * 1e-5, 1.1001 + k * 2e-5])
            t, bid, ask, key, present = RS.load_raw(root, "EURUSD", [d])
            self.assertTrue(np.all(key // 10 == 20260303))
            seg_of = {int(x): int(k % 10) for x, k in zip(t, key)}
            # Tokyo block, then 07-08 (before the missing 09:00), then 10.. are separate segments
            self.assertEqual(seg_of[RS._ms(utc(2026, 3, 2, 23))], 0)
            self.assertEqual(seg_of[RS._ms(utc(2026, 3, 3, 7))], 1)
            self.assertEqual(seg_of[RS._ms(utc(2026, 3, 3, 8))], 1)
            self.assertEqual(seg_of[RS._ms(utc(2026, 3, 3, 10))], 2)
            wt = RS.window_table([d], present)
            sessions = {SS.SESSIONS[s] for s in wt.session}
            self.assertNotIn("LDN_OPEN", sessions)
            self.assertIn("TOKYO", sessions)
            self.assertTrue(any(r[1] == "LDN_OPEN" and r[2].startswith("MISSING_HOUR") for r in wt.excluded))

    def test_holidays_excluded(self):
        wt = RS.window_table([dt.date(2026, 4, 3), dt.date(2026, 3, 20)], present=set())
        reasons = {(r[0], r[1]): r[2] for r in wt.excluded}
        self.assertEqual(reasons[("2026-04-03", "NY_OPEN")], "MARKET_HOLIDAY")
        self.assertEqual(reasons[("2026-03-20", "TOKYO")], "TOKYO_HOLIDAY")


class LabelTests(unittest.TestCase):
    def setUp(self):
        self.wt = RS.WindowTable(np.array([0, 3]), np.array([1000, 5000], np.int64), np.array([2000, 9000], np.int64),
                                 np.array([20260303, 20260303]), [])

    def test_in_session_and_window_start(self):
        t = np.array([999, 1000, 1999, 2000, 5000, 8999, 9000], np.int64)
        m0, s0 = RS.in_session(t, self.wt, 0)
        self.assertEqual(list(m0), [False, True, True, False, False, False, False])
        m3, s3 = RS.in_session(t, self.wt, 3)
        self.assertEqual(list(m3), [False, False, False, False, True, True, False])
        self.assertEqual(int(s3[5]), 5000)

    def test_event_mask_window(self):
        d = dt.date(2026, 6, 17)                              # FOMC day
        ev = RS.event_mask(np.array([RS._ms(utc(2026, 6, 17, 12, 25)), RS._ms(utc(2026, 6, 17, 12, 41)),
                                     RS._ms(utc(2026, 6, 17, 18, 5)), RS._ms(utc(2026, 6, 17, 18, 15))]), [d])
        self.assertEqual(list(ev), [True, False, True, False])  # 08:30 EDT +-10; FOMC 14:00 EDT +-10

    def test_cohorts(self):
        lab = {"event": np.array([False, True, False, False]),
               "weekday": np.array([2, 2, 0, 2]),
               "any_abnormal": np.array([False, False, False, True]),
               "sess": {"X": {"member": np.array([True] * 4), "abnormal": np.array([False, False, False, True])}}}
        self.assertEqual(list(RS.cohort_mask(lab, "PRIMARY", "X")), [True, False, False, False])
        self.assertEqual(list(RS.cohort_mask(lab, "EVENT", "X")), [False, True, False, False])
        self.assertEqual(list(RS.cohort_mask(lab, "ROBUSTNESS", "X")), [False, False, True, False])
        self.assertEqual(list(RS.cohort_mask(lab, "ABNORMAL", "X")), [False, False, False, True])


class StatTests(unittest.TestCase):
    def test_holm_step_down(self):
        h = RS.holm({"a": 0.001, "b": 0.02, "c": 0.004}, alpha=0.025)
        self.assertTrue(h["a"][0]); self.assertTrue(h["c"][0])    # 0.001<=0.025/3, 0.004<=0.025/2
        self.assertTrue(h["b"][0])                                 # 0.02<=0.025/1
        h = RS.holm({"a": 0.001, "b": 0.02, "c": 0.02}, alpha=0.025)
        self.assertFalse(h["b"][0]); self.assertFalse(h["c"][0])   # 0.02 > 0.0125 stops the procedure

    def test_day_bootstrap_resamples_whole_days(self):
        net = np.array([10.0, 10.0, -1.0]); fx = np.array([1, 1, 2])
        means = RS.day_boot(net, fx, 2000)
        self.assertTrue(set(np.round(np.unique(means), 6)) <= {round(19 / 3, 6), 10.0, -1.0})

    def test_week_positive_share(self):
        share, n = RS.week_positive_share(np.array([1.0, -3.0, 2.0, 2.0]), np.array([1, 1, 2, 3]))
        self.assertEqual((share, n), (round(2 / 3, 3), 3))


if __name__ == "__main__":
    unittest.main()
