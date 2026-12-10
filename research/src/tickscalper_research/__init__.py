"""Offline TickScalper research primitives; deliberately contains no trading adapter."""

from .dataset import QuoteTick, load_quote_csv, sha256_file
from .backtest import (
    OpenPositionSnapshot,
    ReplayConfig,
    ReplayMetrics,
    ReplayRejection,
    ReplayResult,
    ReplaySignal,
    ReplayTrade,
    SwapRollover,
    simulate_signals,
)
from .str03 import STR03Config, STR03Signal, evaluate_str03
from .splits import ChronologicalSplit, split_chronologically
from .pipeline import build_str03_research_report, run_str03_partition

__all__ = [
    "QuoteTick",
    "OpenPositionSnapshot",
    "ReplayConfig",
    "ReplayMetrics",
    "ReplayRejection",
    "ReplayResult",
    "ReplaySignal",
    "ReplayTrade",
    "SwapRollover",
    "simulate_signals",
    "load_quote_csv",
    "sha256_file",
    "STR03Config",
    "STR03Signal",
    "evaluate_str03",
    "build_str03_research_report",
    "run_str03_partition",
    "ChronologicalSplit",
    "split_chronologically",
]