"""Load Dukascopy bi5 hourly tick files into contiguous bid/ask arrays.

bi5 = LZMA-compressed big-endian records of 20 bytes:
uint32 ms-offset-in-hour, uint32 ask, uint32 bid, float32 ask_vol, float32 bid_vol.
Prices are integers scaled by 1e5 (EURUSD) or 1e3 (XAUUSD). Volumes are
discarded: Tickmill MT5 does not supply comparable volume for FX/metals.
"""
from __future__ import annotations

import datetime as dt
import lzma
from dataclasses import dataclass
from pathlib import Path

import numpy as np

PRICE_SCALE = {"EURUSD": 1e5, "XAUUSD": 1e3}
TRADE_TICK = {"EURUSD": 1e-5, "XAUUSD": 1e-2}
STUDY_HOURS = (7, 17)       # UTC, inclusive
STUDY_WEEKDAYS = (1, 2, 3)  # Tue-Thu
REC = np.dtype([("ms", ">u4"), ("ask", ">u4"), ("bid", ">u4"), ("av", ">f4"), ("bv", ">f4")])


@dataclass
class Ticks:
    symbol: str
    t: np.ndarray      # int64 epoch milliseconds UTC
    bid: np.ndarray    # float64
    ask: np.ndarray    # float64
    day: np.ndarray    # int32 yyyymmdd, for block bootstrap / splits

    @property
    def mid(self) -> np.ndarray:
        return (self.bid + self.ask) * 0.5

    def __len__(self) -> int:
        return len(self.t)

    def subset(self, mask: np.ndarray) -> "Ticks":
        return Ticks(self.symbol, self.t[mask], self.bid[mask], self.ask[mask], self.day[mask])


def decode_bi5(path: Path, symbol: str, hour_start_ms: int):
    raw = path.read_bytes()
    if not raw:
        return None
    data = lzma.decompress(raw)
    rec = np.frombuffer(data, dtype=REC)
    scale = PRICE_SCALE[symbol]
    t = hour_start_ms + rec["ms"].astype(np.int64)
    return t, rec["bid"].astype(np.float64) / scale, rec["ask"].astype(np.float64) / scale


def load_symbol(raw_dir: Path, symbol: str) -> Ticks:
    ts, bs, as_, ds = [], [], [], []
    for f in sorted((raw_dir / symbol).glob("*.bi5")):
        day_s, hour_s = f.stem.split("_")
        if not (STUDY_HOURS[0] <= int(hour_s) <= STUDY_HOURS[1]):
            continue
        if dt.datetime.strptime(day_s, "%Y%m%d").weekday() not in STUDY_WEEKDAYS:
            continue
        d = dt.datetime.strptime(day_s, "%Y%m%d").replace(tzinfo=dt.timezone.utc)
        hour_ms = int((d + dt.timedelta(hours=int(hour_s))).timestamp() * 1000)
        out = decode_bi5(f, symbol, hour_ms)
        if out is None:
            continue
        t, b, a = out
        ts.append(t); bs.append(b); as_.append(a)
        ds.append(np.full(len(t), int(day_s), dtype=np.int32))
    if not ts:
        raise FileNotFoundError(f"no {symbol} tick files match the study window in {raw_dir}")
    t = np.concatenate(ts); bid = np.concatenate(bs); ask = np.concatenate(as_); day = np.concatenate(ds)
    order = np.argsort(t, kind="stable")
    t, bid, ask, day = t[order], bid[order], ask[order], day[order]
    # Keep only valid two-sided quotes (zero spread is valid, crossed is not).
    ok = (bid > 0) & (ask >= bid)
    t, bid, ask, day = t[ok], bid[ok], ask[ok], day[ok]
    # Mirror the EA tick buffer: only quotes whose bid or ask changed.
    changed = np.r_[True, (np.diff(bid) != 0) | (np.diff(ask) != 0)]
    return Ticks(symbol, t[changed], bid[changed], ask[changed], day[changed])


def load_cached(raw_dir: Path, cache_dir: Path, symbol: str) -> Ticks:
    cache_dir.mkdir(parents=True, exist_ok=True)
    cache = cache_dir / f"{symbol}.npz"
    if cache.exists():
        z = np.load(cache)
        return Ticks(symbol, z["t"], z["bid"], z["ask"], z["day"])
    tk = load_symbol(raw_dir, symbol)
    np.savez(cache, t=tk.t, bid=tk.bid, ask=tk.ask, day=tk.day)
    return tk


# Study calendar (see PREREGISTRATION.md): weeks start on Mondays.
WEEK_STARTS = [dt.date(2026, 10, 5) + dt.timedelta(weeks=i) for i in range(8)]


def week_of(day_yyyymmdd: np.ndarray) -> np.ndarray:
    """1-based study week for each yyyymmdd value; 0 if outside the study."""
    out = np.zeros(len(day_yyyymmdd), dtype=np.int8)
    for i, ws in enumerate(WEEK_STARTS):
        lo = int(ws.strftime("%Y%m%d")); hi = int((ws + dt.timedelta(days=7)).strftime("%Y%m%d"))
        out[(day_yyyymmdd >= lo) & (day_yyyymmdd < hi)] = i + 1
    return out
