from __future__ import annotations

import math
from dataclasses import dataclass

from .dataset import QuoteTick, validate_tick_order


@dataclass(frozen=True, slots=True)
class ChronologicalSplit:
    train: tuple[QuoteTick, ...]
    validation: tuple[QuoteTick, ...]
    test: tuple[QuoteTick, ...]
    embargoed_count: int


def split_chronologically(
    ticks: tuple[QuoteTick, ...] | list[QuoteTick],
    *,
    train_fraction: float,
    validation_fraction: float,
    embargo_ms: int,
) -> ChronologicalSplit:
    ordered = validate_tick_order(ticks)
    for name, value in (
        ("train_fraction", train_fraction),
        ("validation_fraction", validation_fraction),
    ):
        if (
            not isinstance(value, (int, float))
            or isinstance(value, bool)
            or not math.isfinite(value)
            or not 0.0 < value < 1.0
        ):
            raise ValueError(f"{name} must be a finite number between zero and one")
    if train_fraction + validation_fraction >= 1.0:
        raise ValueError("train and validation fractions must leave a test partition")
    if (
        not isinstance(embargo_ms, int)
        or isinstance(embargo_ms, bool)
        or embargo_ms < 0
    ):
        raise ValueError("embargo_ms must be a non-negative integer")

    count = len(ordered)
    train_target = int(count * train_fraction)
    validation_target = int(count * (train_fraction + validation_fraction))
    if train_target < 1 or validation_target >= count:
        raise ValueError("dataset is too small for the requested split")

    # A single millisecond group must never be split between partitions.
    while (
        train_target > 0
        and train_target < count
        and ordered[train_target - 1].time_msc == ordered[train_target].time_msc
    ):
        train_target -= 1
    if train_target < 1:
        raise ValueError("timestamp grouping leaves no training partition")

    train = ordered[:train_target]
    validation_start = train_target
    train_cutoff = train[-1].time_msc + embargo_ms
    while (
        validation_start < count
        and ordered[validation_start].time_msc <= train_cutoff
    ):
        validation_start += 1

    validation_end = max(validation_target, validation_start + 1)
    if validation_end >= count:
        raise ValueError("embargo leaves no validation or test partition")
    while (
        validation_end < count
        and ordered[validation_end - 1].time_msc == ordered[validation_end].time_msc
    ):
        validation_end += 1
    if validation_end >= count:
        raise ValueError("timestamp grouping leaves no test partition")

    validation = ordered[validation_start:validation_end]
    if not validation:
        raise ValueError("embargo leaves no validation partition")
    test_start = validation_end
    validation_cutoff = validation[-1].time_msc + embargo_ms
    while test_start < count and ordered[test_start].time_msc <= validation_cutoff:
        test_start += 1

    test = ordered[test_start:]
    if not test:
        raise ValueError("embargo leaves no test partition")

    return ChronologicalSplit(
        train=train,
        validation=validation,
        test=test,
        embargoed_count=count - len(train) - len(validation) - len(test),
    )