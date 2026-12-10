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
from .pipeline import (
    build_matched_strategy_comparison_report,
    build_str03_research_report,
    run_str02_partition,
    run_str03_partition,
)
from .str02 import STR02Config, STR02Signal, evaluate_str02
from .metadata import (
    MT5ExportMetadata,
    load_mt5_export_metadata,
    verify_mt5_export_metadata,
)

__all__ = [
    "QuoteTick",
    "MT5ExportMetadata",
    "load_mt5_export_metadata",
    "verify_mt5_export_metadata",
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
    "build_matched_strategy_comparison_report",
    "build_str03_research_report",
    "run_str02_partition",
    "STR02Config",
    "STR02Signal",
    "evaluate_str02",
    "run_str03_partition",
    "ChronologicalSplit",
    "split_chronologically",
]