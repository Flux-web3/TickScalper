"""Python <-> MQL5 equivalence for the registry modules (STR-03, STR-04N, STR-05, STR-16 setups).

The MQL5 module sources in src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Include/
TickScalperModules are written in the subset of MQL5 that is also C++. This
test compiles those exact files with g++ (plus a shim for Math* built-ins),
feeds a tick stream through them the way the EA does, and requires every
signal (quote, direction, SL and TP distance) to match the research
implementation in hft_study.catalog on the same stream, for every grid
configuration and both symbols.

What this proves: the module logic in the MQL5 source equals the researched
logic. It does not prove MT5 runtime behaviour (tick delivery, order
handling); MetaEditor compilation is verified separately by native compile.
Optional env TSM_EQUIV_TICKS=<csv> adds a run on a real tick file
(t_ms,bid,ask,day).
"""
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from hft_study import catalog as C  # noqa: E402
from hft_study import strategies as S  # noqa: E402
from hft_study.data import TRADE_TICK, Ticks  # noqa: E402
from hft_study.run_study import _prior_move  # noqa: E402

REPO = HERE.parents[1]
MODULES = REPO / "src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Include/TickScalperModules"
PRICE_SCALE = {"EURUSD": 1e5, "XAUUSD": 1e3}
CAP = {"EURUSD": 12.0, "XAUUSD": 60.0}


def synthetic(symbol: str, days=3, seed=11) -> Ticks:
    """Deterministic stream with calm/compression phases, impulses, shocks,
    pullbacks, spread changes and feed gaps (to exercise every branch)."""
    rng = np.random.default_rng(seed + (0 if symbol == "EURUSD" else 1))
    # integer price units: EURUSD 1e-5 (= 1 trade tick), XAUUSD 1e-3 (= 0.1 trade tick);
    # XAU moves ~10x more trade ticks than EUR, so one step is 100 units (10 ticks)
    tick_mult = 1 if symbol == "EURUSD" else 100
    ts, bs, as_, ds = [], [], [], []
    base = 1_780_000_000_000
    for d in range(days):
        t = base + d * 86_400_000
        price = 110_000 if symbol == "EURUSD" else 400_000     # integer price units
        n = 40_000
        regime = 0
        for k in range(n):
            if k % 400 == 0:
                regime = rng.integers(0, 5)                    # 0 calm, 1 trend, 2 shock, 3 chop, 4 impulse-pullback
            gap = int(rng.exponential(60 if regime != 0 else 150)) + 1
            if rng.random() < 0.003:
                gap += int(rng.integers(500, 3000))            # feed gaps
            t += gap
            if regime == 0:
                step = rng.choice([-1, 0, 1], p=[0.25, 0.5, 0.25])
            elif regime == 1:
                step = rng.choice([-1, 1, 2], p=[0.3, 0.4, 0.3]) * (1 if (k // 400) % 2 else -1)
            elif regime == 2:
                step = int(rng.normal(0, 6)) if rng.random() < 0.05 else rng.choice([-1, 0, 1])
            elif regime == 3:
                step = rng.choice([-2, -1, 1, 2])
            else:
                pattern = [2] * 12 + [-3] * int(rng.integers(2, 6)) + [3] * 3
                step = pattern[k % len(pattern)] * (1 if (k // 400) % 2 else -1)
            price += int(step) * tick_mult
            spread = int(rng.choice([0, 1, 2, 3, 5, 15], p=[0.2, 0.3, 0.25, 0.15, 0.08, 0.02])) * \
                (1 if symbol == "EURUSD" else 80)
            bid = price
            ask = price + spread
            ts.append(t); bs.append(bid / PRICE_SCALE[symbol]); as_.append(ask / PRICE_SCALE[symbol])
            ds.append(20260301 + d)
    t = np.array(ts, np.int64); bid = np.array(bs); ask = np.array(as_); day = np.array(ds, np.int32)
    changed = np.r_[True, (np.diff(bid) != 0) | (np.diff(ask) != 0)]
    return Ticks(symbol, t[changed], bid[changed], ask[changed], day[changed])


def load_csv(path) -> Ticks:
    a = np.loadtxt(path, delimiter=",", dtype=np.float64)
    sym = os.environ.get("TSM_EQUIV_SYMBOL", "EURUSD")
    return Ticks(sym, a[:, 0].astype(np.int64), a[:, 1], a[:, 2], a[:, 3].astype(np.int32))


@unittest.skipIf(shutil.which("g++") is None, "g++ not available")
class Mql5EquivalenceTests(unittest.TestCase):
    exe: Path
    tmp: tempfile.TemporaryDirectory

    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.exe = Path(cls.tmp.name) / "tsm_driver"
        r = subprocess.run(["g++", "-std=c++17", "-O2", "-Wall", "-Wextra", "-Werror",
                            "-include", str(HERE / "mql5_equiv/mql5_shim.h"), f"-I{MODULES}",
                            str(HERE / "mql5_equiv/driver.cpp"), "-o", str(cls.exe)],
                           capture_output=True, text=True)
        if r.returncode != 0:
            raise AssertionError("MQL5 module source failed to compile as C++:\n" + r.stderr)
        cls.streams = {s: synthetic(s) for s in ("EURUSD", "XAUUSD")}
        cls.csv = {}
        for s, tk in cls.streams.items():
            p = Path(cls.tmp.name) / f"{s}.csv"
            with open(p, "w") as f:
                for row in zip(tk.t, tk.bid, tk.ask, tk.day):
                    f.write(f"{int(row[0])},{float(row[1])!r},{float(row[2])!r},{int(row[3])}\n")
            cls.csv[s] = p

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def mql5(self, csv, module, tick, params):
        with open(csv) as f:
            r = subprocess.run([str(self.exe), module, repr(tick), *map(repr, params)], stdin=f,
                               capture_output=True, text=True, check=True)
        rows = [line.split(",") for line in r.stdout.split()]
        if not rows:
            return np.zeros(0, np.int64), np.zeros(0, np.int64), np.zeros(0), np.zeros(0)
        a = np.array(rows, dtype=np.float64)
        return a[:, 0].astype(np.int64), a[:, 1].astype(np.int64), a[:, 2], a[:, 3]

    def compare(self, label, py, mq):
        pi, pd, psl, ptp = py
        mi, md, msl, mtp = mq
        self.assertEqual(list(pi), list(mi), f"{label}: signal quotes differ")
        self.assertEqual(list(pd), list(md), f"{label}: directions differ")
        np.testing.assert_allclose(msl, psl, rtol=1e-9, atol=1e-9, err_msg=f"{label}: SL differs")
        np.testing.assert_allclose(mtp, ptp, rtol=1e-9, atol=1e-9, err_msg=f"{label}: TP differs")
        return len(pi)

    def run_family(self, tk, csv, family):
        sym = tk.symbol
        tick = TRADE_TICK[sym]
        total = 0
        S.clear_cache()
        for p in C.GRID[family]:
            if family == "STR03_BRK":
                sig = C.str03_breakout(tk, S._rolling_sigma(tk, 1000), spread_cap=CAP[sym], **p)
                params = (p["wc_ms"], p["c"], p["b"], p["tp_sig"], p["sl_sig"], CAP[sym])
                mq = self.mql5(csv, "STR03", tick, params)
            elif family == "STR04_NORM":
                sig = C.str04_norm(tk, S._rolling_sigma(tk, 1000), spread_cap=CAP[sym],
                                   **{**p, "fr": tuple(p["fr"])})
                params = (p["lookback"], p["min_disp"], p["fr"][0], p["fr"][1],
                          1.0 if p["exits"] == "SIGMA" else 0.0, CAP[sym], C.SCALE[sym])
                mq = self.mql5(csv, "STR04", tick, params)
            else:
                q = dict(p); w = q.pop("w")
                sig = C.str05_snap(tk, S._window_move(tk, w), S._rolling_sigma(tk, w), _prior_move(tk, w),
                                   S._rolling_sigma(tk, 60_000), spread_cap=CAP[sym], **q)
                params = (w, p["k"], p["f"], CAP[sym])
                mq = self.mql5(csv, "STR05", tick, params)
            if family == "STR04_NORM" and p["exits"] == "EA":
                psl = np.full(len(sig.idx), sig.rules.sl_ticks); ptp = np.zeros(len(sig.idx))
            else:
                psl, ptp = sig.sl_ticks, sig.tp_ticks
            total += self.compare(f"{sym} {family} {p}", (sig.idx, sig.direction, psl, ptp), mq)
        return total

    def test_str03_matches_research(self):
        for s, tk in self.streams.items():
            self.assertGreater(self.run_family(tk, self.csv[s], "STR03_BRK"), 10, f"{s}: too few signals to test")  # noqa: E501

    def test_str04_matches_research(self):
        for s, tk in self.streams.items():
            self.assertGreater(self.run_family(tk, self.csv[s], "STR04_NORM"), 10, f"{s}: too few signals to test")  # noqa: E501

    def test_str05_matches_research(self):
        for s, tk in self.streams.items():
            self.assertGreater(self.run_family(tk, self.csv[s], "STR05_SNAP"), 10, f"{s}: too few signals to test")  # noqa: E501

    def run_str16(self, tk, csv):
        """Every STR16_ENV / STR16_MA grid config: per-quote setup direction and
        spread-gate flag equal exactly; bands equal to 1e-12 relative."""
        sym = tk.symbol
        tick = TRADE_TICK[sym]
        setups = 0
        for fam in ("STR16_ENV", "STR16_MA"):
            for p in C.GRID[fam]:
                period = p.get("period", 5); bands = p.get("bands", "ENV"); tf = p.get("tf_min", 1)
                st, g, lo, up = C.str16_setup(tk, p["filt"], p["gate"], p["dev"], period, bands, tf)
                params = (period, p["dev"], 1 if bands == "LWMA" else 0, tf, p["filt"],
                          -1.0 if p["gate"] is None else p["gate"])
                with open(csv) as f:
                    r = subprocess.run([str(self.exe), "STR16", repr(tick), *map(str, params)], stdin=f,
                                       capture_output=True, text=True, check=True)
                rows = [line.split(",") for line in r.stdout.split()]
                self.assertEqual(len(rows), len(tk))
                a = np.array(rows, dtype=np.float64)
                label = f"{sym} {fam} {p}"
                self.assertEqual(np.flatnonzero(a[:, 0] != st)[:5].tolist(), [], f"{label}: setups differ")
                self.assertEqual(np.flatnonzero(a[:, 1].astype(bool) != g)[:5].tolist(), [], f"{label}: gate")
                self.assertTrue(np.array_equal(np.isnan(a[:, 2]), ~np.isfinite(lo)), f"{label}: band validity")
                ok = np.isfinite(lo)
                np.testing.assert_allclose(a[ok, 2], lo[ok], rtol=1e-12, err_msg=f"{label}: lower")
                np.testing.assert_allclose(a[ok, 3], up[ok], rtol=1e-12, err_msg=f"{label}: upper")
                setups += int(np.count_nonzero(st))
        return setups

    def test_str16_setups_match_research(self):
        for s, tk in self.streams.items():
            self.assertGreater(self.run_str16(tk, self.csv[s]), 10, f"{s}: too few STR-16 setups to test")

    def test_session_clock_matches_zoneinfo(self):
        """Every 7 minutes from 2026-01-01 to 2028-12-31 (all UK/US DST
        transitions of three years, incl. the US-only DST weeks): the MQL5
        rule-based calendar equals the zoneinfo-based research calendar."""
        import datetime as dt
        from hft_study import sessions as SS
        start = dt.datetime(2026, 1, 1, tzinfo=dt.timezone.utc)
        stamps = [start + dt.timedelta(minutes=7 * k) for k in range(int(3 * 366 * 24 * 60 / 7))]
        ms = [int(x.timestamp() * 1000) for x in stamps]
        r = subprocess.run([str(self.exe), "CLOCK"], input="\n".join(map(str, ms)) + "\n",
                           capture_output=True, text=True, check=True)
        got = [tuple(map(int, line.split(","))) for line in r.stdout.split()]
        self.assertEqual(len(got), len(ms))
        bit = {name: 1 << i for i, name in enumerate(("TOKYO", "LDN_OPEN", "LDN_NY_OVERLAP", "NY_OPEN", "NY_LATE"))}
        bit.update({"LONDON": 32, "OVERLAP": 4, "NEW_YORK": 64})   # A5 exclusive sessions (bits 32/64)
        cache = {}
        bad = []
        for x, u, (mask, blk, wd) in zip(stamps, ms, got):
            d = x.date()
            if d not in cache:
                wins = (SS._windows_a4(d) + SS._windows_a5(d)) if d.weekday() < 5 else []
                evs = [(a, b) for a, b in SS.event_windows_for(d)][:2] if d.weekday() < 5 else []
                cache[d] = (wins, evs)
            wins, evs = cache[d]
            exp = 0
            for w in wins:
                if w.start_utc <= x < w.end_utc:
                    exp |= bit[w.session]
            exp_blk = int(any(a <= x < b for a, b in evs))
            if (mask, blk, wd) != (exp, exp_blk, d.weekday()):
                bad.append((x.isoformat(), mask, exp, blk, exp_blk))
        self.assertEqual(bad[:5], [], f"{len(bad)} mismatches")

    @unittest.skipUnless(os.environ.get("TSM_EQUIV_TICKS"), "no real tick file given")
    def test_real_ticks(self):
        tk = load_csv(os.environ["TSM_EQUIV_TICKS"])
        n = 0
        for fam in ("STR03_BRK", "STR04_NORM", "STR05_SNAP"):
            n += self.run_family(tk, os.environ["TSM_EQUIV_TICKS"], fam)
        n16 = self.run_str16(tk, os.environ["TSM_EQUIV_TICKS"])
        print(f"real-tick equivalence: {n} signals and {n16} STR-16 setup quotes matched")


if __name__ == "__main__":
    unittest.main()
