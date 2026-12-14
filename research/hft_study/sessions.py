"""Controlled-session definitions for pre-registration amendment A4.

All windows are defined in *local* exchange time and converted per date with
the IANA time-zone database (zoneinfo), so London and New York daylight-saving
changes are handled independently. Nothing here uses a fixed UTC offset.

FX trading day: rolls at 17:00 America/New_York (the conventional FX day and
the broker rollover). A quote belongs to the FX day whose 17:00 NY close
follows it, so the Tokyo morning and the same calendar day's London/New York
sessions share one trading day and one feature warm-up.
"""
from __future__ import annotations

import datetime as dt
from dataclasses import dataclass
from zoneinfo import ZoneInfo

UTC = dt.timezone.utc
TOKYO = ZoneInfo("Asia/Tokyo")
LONDON = ZoneInfo("Europe/London")
NEW_YORK = ZoneInfo("America/New_York")

# Broker server time ASSUMPTION (verified by the EA at runtime, never trusted):
# Tickmill MT5 servers run on UTC+2, UTC+3 while US daylight saving is in force
# (so the 17:00 New York rollover is always 00:00 server time).
def broker_server_offset(utc_instant: dt.datetime) -> dt.timedelta:
    ny = utc_instant.astimezone(NEW_YORK)
    return dt.timedelta(hours=3 if ny.dst() else 2)


@dataclass(frozen=True)
class Window:
    session: str
    start_utc: dt.datetime
    end_utc: dt.datetime   # exclusive

    @property
    def minutes(self) -> int:
        return int((self.end_utc - self.start_utc).total_seconds() // 60)


def _local(day: dt.date, hh: int, mm: int, tz: ZoneInfo) -> dt.datetime:
    return dt.datetime(day.year, day.month, day.day, hh, mm, tzinfo=tz).astimezone(UTC)


import os as _os

# Amendment A5: TS_SESSION_SET=A5 selects three mutually exclusive sessions
# (London-only / London-NY overlap / New-York-only). Default A4 = the five
# frozen A4 windows, unchanged.
SESSION_SET = _os.environ.get("TS_SESSION_SET", "A4")
SESSIONS = (("LONDON", "OVERLAP", "NEW_YORK") if SESSION_SET == "A5"
            else ("TOKYO", "LDN_OPEN", "LDN_NY_OVERLAP", "NY_OPEN", "NY_LATE"))

# Core trading sessions used for the overlap (FX convention): 08:00-17:00 local
# in both London and New York.
CORE_OPEN, CORE_CLOSE = (8, 0), (17, 0)


def windows_for(day: dt.date) -> list[Window]:
    return _windows_a5(day) if SESSION_SET == "A5" else _windows_a4(day)


def _windows_a5(day: dt.date) -> list[Window]:
    """A5 (PREREGISTRATION A5.1): core hours 08:00-17:00 local in London and in
    New York, split so no instant belongs to two sessions:
      LONDON   = London 08:00 -> overlap start
      OVERLAP  = max(London open, NY open) -> min(London close, NY close)
      NEW_YORK = overlap end -> New York 17:00 (the FX day rollover)
    All bounds come from zoneinfo, so the DST-mismatch weeks (US changes before
    or after the UK) are handled without fixed UTC offsets."""
    lo, lc = _local(day, *CORE_OPEN, LONDON), _local(day, *CORE_CLOSE, LONDON)
    no, nc = _local(day, *CORE_OPEN, NEW_YORK), _local(day, *CORE_CLOSE, NEW_YORK)
    o_start, o_end = max(lo, no), min(lc, nc)
    return [Window("LONDON", lo, o_start), Window("OVERLAP", o_start, o_end), Window("NEW_YORK", o_end, nc)]


def _windows_a4(day: dt.date) -> list[Window]:
    """The five frozen research windows for calendar date `day` (local dates:
    Tokyo morning of `day`, London/New York of `day`)."""
    out = [
        Window("TOKYO", _local(day, 9, 0, TOKYO), _local(day, 12, 0, TOKYO)),
        Window("LDN_OPEN", _local(day, 8, 0, LONDON), _local(day, 11, 0, LONDON)),
    ]
    ldn_open = _local(day, *CORE_OPEN, LONDON); ldn_close = _local(day, *CORE_CLOSE, LONDON)
    ny_open = _local(day, *CORE_OPEN, NEW_YORK); ny_close = _local(day, *CORE_CLOSE, NEW_YORK)
    o_start, o_end = max(ldn_open, ny_open), min(ldn_close, ny_close)
    if o_end > o_start:
        out.append(Window("LDN_NY_OVERLAP", o_start, o_end))
    out += [
        Window("NY_OPEN", _local(day, 8, 0, NEW_YORK), _local(day, 11, 0, NEW_YORK)),
        Window("NY_LATE", _local(day, 11, 0, NEW_YORK), _local(day, 14, 0, NEW_YORK)),
    ]
    return out


def fx_day(utc_instant: dt.datetime) -> dt.date:
    """FX trading day: the NY calendar date of the next 17:00 New York close."""
    ny = utc_instant.astimezone(NEW_YORK)
    return (ny + dt.timedelta(days=1)).date() if ny.hour >= 17 else ny.date()


# ---------------------------------------------------------------- frozen dataset
def _weekdays(a: dt.date, b: dt.date) -> list[dt.date]:
    return [a + dt.timedelta(d) for d in range((b - a).days + 1) if (a + dt.timedelta(d)).weekday() < 5]


SPLITS = {
    # Fresh data only: none of these dates is in the A1-A3 sample (2026-10-05..11-27).
    "DEV": _weekdays(dt.date(2026, 3, 2), dt.date(2026, 4, 24)),     # 8 weeks; includes the US-only DST weeks Mar 9-27
    "VAL": _weekdays(dt.date(2026, 6, 1), dt.date(2026, 6, 26)),     # 4 weeks (summer time)
    "TEST": _weekdays(dt.date(2026, 8, 3), dt.date(2026, 9, 11))     # 6 weeks summer time
            + _weekdays(dt.date(2026, 11, 30), dt.date(2026, 12, 11)),  # 2 weeks winter time
}

# Whole-market holidays (UK and/or US) excluded from every cohort; Japanese
# holidays excluded from the TOKYO window only.
MARKET_HOLIDAYS = {dt.date(2026, 4, 3), dt.date(2026, 4, 6), dt.date(2026, 8, 31), dt.date(2026, 9, 7)}
TOKYO_HOLIDAYS = {dt.date(2026, 3, 20), dt.date(2026, 8, 11)}

# Scheduled-event cohort (kept OUT of the ordinary baseline): entries within
# +-10 minutes of 08:30 and 10:00 New York on every weekday (US data releases),
# and of 14:00 New York on 2026 FOMC decision days.
EVENT_TIMES_NY = ((8, 30), (10, 0))
FOMC_DAYS_2026 = {dt.date(2026, 1, 28), dt.date(2026, 3, 18), dt.date(2026, 4, 29), dt.date(2026, 6, 17),
                  dt.date(2026, 7, 29), dt.date(2026, 9, 16), dt.date(2026, 10, 28), dt.date(2026, 12, 9)}
EVENT_HALF_WIDTH = dt.timedelta(minutes=10)


def event_windows_for(day: dt.date) -> list[tuple[dt.datetime, dt.datetime]]:
    times = list(EVENT_TIMES_NY) + ([(14, 0)] if day in FOMC_DAYS_2026 else [])
    return [(_local(day, h, m, NEW_YORK) - EVENT_HALF_WIDTH, _local(day, h, m, NEW_YORK) + EVENT_HALF_WIDTH)
            for h, m in times]


def download_hours_utc(day: dt.date) -> list[dt.datetime]:
    """UTC hour files needed for `day`: every hour touched by a window plus a
    one-hour feature warm-up before each window (never inside rollover)."""
    hours = set()
    for w in windows_for(day):
        t = w.start_utc - dt.timedelta(hours=1)
        while t < w.end_utc:
            hours.add(t.replace(minute=0, second=0, microsecond=0))
            t += dt.timedelta(minutes=30)
    return sorted(hours)


def calendar_rows():
    """One row per (split, date, session): local and UTC bounds and the assumed
    broker server-time bounds, for the committed audit calendar."""
    for split, days in SPLITS.items():
        for d in days:
            for w in windows_for(d):
                excluded = ("MARKET_HOLIDAY" if d in MARKET_HOLIDAYS else
                            "TOKYO_HOLIDAY" if (w.session == "TOKYO" and d in TOKYO_HOLIDAYS) else "")
                off = broker_server_offset(w.start_utc)
                yield {
                    "split": split, "date": d.isoformat(), "weekday": d.strftime("%a"),
                    "cohort": "PRIMARY_TUE_THU" if d.weekday() in (1, 2, 3) else "ROBUSTNESS_MON_FRI",
                    "session": w.session,
                    "start_utc": w.start_utc.strftime("%Y-%m-%d %H:%M"), "end_utc": w.end_utc.strftime("%Y-%m-%d %H:%M"),
                    "minutes": w.minutes,
                    "start_server_assumed": (w.start_utc + off).strftime("%Y-%m-%d %H:%M"),
                    "server_utc_offset_h": int(off.total_seconds() // 3600),
                    "excluded": excluded,
                }
