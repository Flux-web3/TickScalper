from __future__ import annotations

import re
from dataclasses import asdict, replace
from typing import Any, Sequence

from .backtest import ReplayConfig, ReplaySignal, SwapRollover, simulate_signals
from .costs import CostModel
from .dataset import QuoteTick
from .splits import split_chronologically
from .str03 import STR03Config, evaluate_str03

_SHA256 = re.compile(r"^[0-9a-f]{64}$")
_SHA1 = re.compile(r"^[0-9a-f]{40}$")


def _partition_rollovers(
    schedule: tuple[SwapRollover, ...],
    first_time_msc: int,
    last_time_msc: int,
) -> tuple[SwapRollover, ...]:
    return tuple(
        item for item in schedule
        if first_time_msc <= item.time_msc <= last_time_msc
    )


def run_str03_partition(
    ticks: Sequence[QuoteTick],
    *,
    costs: CostModel,
    strategy_config: STR03Config,
    replay_config: ReplayConfig,
) -> dict[str, Any]:
    """Generate STR-03 candidates and replay them only inside this partition."""
    if not ticks:
        raise ValueError("research partition must contain quote records")

    candidates = evaluate_str03(
        ticks,
        trade_tick_size=costs.tick_size,
        config=strategy_config,
    )
    signals = tuple(
        ReplaySignal(
            signal_id=f"STR03-{index:06d}-{item.time_msc}-{item.sequence}",
            time_msc=item.time_msc,
            sequence=item.sequence,
            direction=item.direction,
        )
        for index, item in enumerate(candidates, start=1)
    )

    partition_config = replace(
        replay_config,
        swap_rollovers=_partition_rollovers(
            replay_config.swap_rollovers,
            ticks[0].time_msc,
            ticks[-1].time_msc,
        ),
    )
    result = simulate_signals(
        ticks,
        signals,
        costs=costs,
        config=partition_config,
    )
    return {
        "quote_count": len(ticks),
        "range_start_time_msc": ticks[0].time_msc,
        "range_end_time_msc": ticks[-1].time_msc,
        "candidate_count": len(candidates),
        "candidates": [asdict(item) for item in candidates],
        "replay": asdict(result),
    }


def build_str03_research_report(
    ticks: Sequence[QuoteTick],
    *,
    costs: CostModel,
    strategy_config: STR03Config,
    replay_config: ReplayConfig,
    train_fraction: float,
    validation_fraction: float,
    embargo_ms: int,
    experiment_id: str,
    source_commit: str,
    dataset_sha256: str,
    cost_model_sha256: str,
    config_sha256: str,
) -> dict[str, Any]:
    """Build a reproducible, three-part chronological STR-03 report.

    The strategy configuration is fixed across all three partitions. Each
    partition is evaluated independently so no feature window or position can
    carry across train/validation/test boundaries.
    """
    if not _SHA1.fullmatch(source_commit):
        raise ValueError("source_commit must be a full 40-character Git SHA")
    for name, value in (
        ("dataset_sha256", dataset_sha256),
        ("cost_model_sha256", cost_model_sha256),
        ("config_sha256", config_sha256),
    ):
        if not _SHA256.fullmatch(value):
            raise ValueError(f"{name} must be a lowercase SHA-256")

    split = split_chronologically(
        ticks,
        train_fraction=train_fraction,
        validation_fraction=validation_fraction,
        embargo_ms=embargo_ms,
    )
    partitions = {
        "train": split.train,
        "validation": split.validation,
        "test": split.test,
    }
    partition_reports = {
        name: run_str03_partition(
            partition,
            costs=costs,
            strategy_config=strategy_config,
            replay_config=replay_config,
        )
        for name, partition in partitions.items()
    }

    return {
        "report_schema_version": "1.0",
        "experiment_id": experiment_id,
        "strategy_id": "STR-03",
        "strategy_version": "0.1.0",
        "source_commit": source_commit,
        "dataset_sha256": dataset_sha256,
        "cost_model_sha256": cost_model_sha256,
        "config_sha256": config_sha256,
        "instrument": costs.symbol,
        "broker": costs.broker,
        "broker_server": costs.server,
        "account_currency": costs.account_currency,
        "tick_size": costs.tick_size,
        "tick_value_per_lot": costs.tick_value_per_lot,
        "dataset_quote_count": len(ticks),
        "dataset_start_time_msc": ticks[0].time_msc,
        "dataset_end_time_msc": ticks[-1].time_msc,
        "split": {
            "train_fraction": train_fraction,
            "validation_fraction": validation_fraction,
            "embargo_ms": embargo_ms,
            "embargoed_quote_count": split.embargoed_count,
            "train_quote_count": len(split.train),
            "validation_quote_count": len(split.validation),
            "test_quote_count": len(split.test),
        },
        "fixed_strategy_config": asdict(strategy_config),
        "fixed_replay_config": asdict(replay_config),
        "partitions": partition_reports,
        "research_boundary": (
            "Offline deterministic quote replay only. Not broker execution "
            "equivalence, profitability evidence, or LIVE readiness."
        ),
    }