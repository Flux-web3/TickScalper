"""Offline TickScalper research primitives; deliberately contains no trading adapter."""

from .dataset import QuoteTick, load_quote_csv, sha256_file
from .str03 import STR03Config, STR03Signal, evaluate_str03
from .splits import ChronologicalSplit, split_chronologically

__all__ = [
    "QuoteTick",
    "load_quote_csv",
    "sha256_file",
    "STR03Config",
    "STR03Signal",
    "evaluate_str03",
    "ChronologicalSplit",
    "split_chronologically",
]