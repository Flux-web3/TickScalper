from __future__ import annotations

import csv
import hashlib
import math
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

CANONICAL_QUOTE_COLUMNS = (
    "time_msc",
    "sequence",
    "bid",
    "ask",
    "last",
    "volume",
    "volume_real",
    "flags",
)


@dataclass(frozen=True, slots=True)
class QuoteTick:
    time_msc: int
    sequence: int
    bid: float
    ask: float
    last: float
    volume: int
    volume_real: float
    flags: int

    def __post_init__(self) -> None:
        for name, value in (
            ("time_msc", self.time_msc),
            ("sequence", self.sequence),
            ("volume", self.volume),
            ("flags", self.flags),
        ):
            if not isinstance(value, int) or isinstance(value, bool):
                raise ValueError(f"{name} must be an integer")
        if self.time_msc <= 0:
            raise ValueError("time_msc must be positive")
        if self.sequence < 0:
            raise ValueError("sequence must be non-negative")
        if self.volume < 0 or self.flags < 0:
            raise ValueError("volume and flags must be non-negative")

        for name, value in (
            ("bid", self.bid),
            ("ask", self.ask),
            ("last", self.last),
            ("volume_real", self.volume_real),
        ):
            if (
                not isinstance(value, (int, float))
                or isinstance(value, bool)
                or not math.isfinite(value)
            ):
                raise ValueError(f"{name} must be a finite number")
        if self.bid <= 0 or self.ask < self.bid:
            raise ValueError("quote must have positive bid and ask >= bid")
        if self.last < 0 or self.volume_real < 0:
            raise ValueError("last and volume_real must be non-negative")

    @property
    def mid(self) -> float:
        return self.bid + (self.ask - self.bid) / 2.0

    @property
    def spread(self) -> float:
        return self.ask - self.bid


def validate_tick_order(ticks: Iterable[QuoteTick]) -> tuple[QuoteTick, ...]:
    materialized = tuple(ticks)
    if not materialized:
        raise ValueError("dataset contains no quote records")

    previous_time = 0
    previous_sequence = -1
    for index, tick in enumerate(materialized):
        if not isinstance(tick, QuoteTick):
            raise ValueError(f"invalid quote record type at row {index + 1}")
        if tick.time_msc < previous_time:
            raise ValueError(f"non-monotonic time_msc at row {index + 1}")
        if tick.sequence <= previous_sequence:
            raise ValueError(f"sequence must increase strictly at row {index + 1}")
        previous_time = tick.time_msc
        previous_sequence = tick.sequence
    return materialized


def load_quote_csv(path: str | Path) -> tuple[QuoteTick, ...]:
    source = Path(path)
    with source.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        if tuple(reader.fieldnames or ()) != CANONICAL_QUOTE_COLUMNS:
            raise ValueError(
                "CSV header must exactly match: " + ",".join(CANONICAL_QUOTE_COLUMNS)
            )

        ticks: list[QuoteTick] = []
        for row_number, row in enumerate(reader, start=2):
            if None in row or any(row.get(column) is None for column in CANONICAL_QUOTE_COLUMNS):
                raise ValueError(f"malformed CSV row {row_number}")
            try:
                tick = QuoteTick(
                    time_msc=int(row["time_msc"]),
                    sequence=int(row["sequence"]),
                    bid=float(row["bid"]),
                    ask=float(row["ask"]),
                    last=float(row["last"]),
                    volume=int(row["volume"]),
                    volume_real=float(row["volume_real"]),
                    flags=int(row["flags"]),
                )
            except (TypeError, ValueError, OverflowError) as exc:
                raise ValueError(f"invalid value on CSV row {row_number}: {exc}") from exc
            ticks.append(tick)

    return validate_tick_order(ticks)


def sha256_file(path: str | Path) -> str:
    digest = hashlib.sha256()
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()