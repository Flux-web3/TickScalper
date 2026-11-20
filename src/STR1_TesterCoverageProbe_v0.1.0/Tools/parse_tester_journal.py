#!/usr/bin/env python3
"""Conservatively summarize MT5 Strategy Tester real/generated tick Journal lines.

This parser does not infer tick provenance from the probe CSV. It reads the
Strategy Tester/agent Journal, where MT5 reports run-level minute counts.
Unreported categories remain unknown unless the operator explicitly opts into
--assume-unreported-zero after reviewing the complete Journal.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

SUMMARY_RE = re.compile(
    r"\breal ticks (?P<kind>absent|discarded) for "
    r"(?P<count>\d+) minutes? (?:of|out of) "
    r"(?P<total>\d+) total minute bars\b",
    re.IGNORECASE,
)
DAILY_RE = re.compile(
    r"\breal ticks (?P<kind>absent|discarded) for "
    r"(?P<count>\d+) minutes? (?:of|out of) "
    r"(?P<total>\d+) total minute bars within a day\b",
    re.IGNORECASE,
)
HISTORY_START_RE = re.compile(
    r"\bticks data begins from (?P<date>\d{4}\.\d{2}\.\d{2}\s+\d{2}:\d{2}(?::\d{2})?)",
    re.IGNORECASE,
)
AGENT_REAL_START_RE = re.compile(
    r"\breal ticks begin from (?P<date>\d{4}\.\d{2}\.\d{2}\s+\d{2}:\d{2}(?::\d{2})?)",
    re.IGNORECASE,
)

SYMBOL_PREFIX_RE = re.compile(
    r"\b(?:Core\s+\d+|Tester)\s+(?P<symbol>[^\s:]+)\s*:",
    re.IGNORECASE,
)


def _line_matches_symbol(line: str, symbol: str | None) -> bool:
    if not symbol:
        return True

    # Journal layouts normally prefix records with "Core N SYMBOL :" or
    # "Tester SYMBOL:". Match that complete symbol token, never a substring:
    # EURUSD must not capture EURUSD.a (or vice versa).
    matches = list(
        re.finditer(
            r"\b(?:Core\s+\d+|Tester)\s+(?P<symbol>[A-Za-z0-9][A-Za-z0-9_.-]*)\s*:",
            line,
            re.IGNORECASE,
        )
    )
    if not matches:
        # Some builds emit the symbol token without the Core/Tester label.
        matches = list(
            re.finditer(
                r"(?<![A-Za-z0-9_.-])(?P<symbol>[A-Za-z0-9][A-Za-z0-9_.-]*)\s*:",
                line,
                re.IGNORECASE,
            )
        )
    if not matches:
        return False
    return matches[-1].group("symbol").casefold() == symbol.casefold()


def decode_journal_bytes(raw: bytes) -> tuple[str, str]:
    """Decode a saved MT5 Journal without assuming a single Windows encoding."""
    if raw.startswith((bytes.fromhex("fffe"), bytes.fromhex("feff"))):
        return raw.decode("utf-16"), "utf-16"

    if raw.startswith(bytes.fromhex("efbbbf")):
        return raw.decode("utf-8-sig"), "utf-8-sig"

    # Some Windows logs can be UTF-16LE/BE without a byte-order mark.
    if len(raw) >= 4 and len(raw) % 2 == 0:
        sample = raw[: min(len(raw), 8192)]
        even = sample[0::2]
        odd = sample[1::2]
        even_zero_ratio = even.count(0) / max(1, len(even))
        odd_zero_ratio = odd.count(0) / max(1, len(odd))
        if odd_zero_ratio > 0.20 and even_zero_ratio < 0.05:
            return raw.decode("utf-16-le"), "utf-16-le"
        if even_zero_ratio > 0.20 and odd_zero_ratio < 0.05:
            return raw.decode("utf-16-be"), "utf-16-be"

    try:
        return raw.decode("utf-8"), "utf-8"
    except UnicodeDecodeError:
        # MT5/Windows installations may still produce a legacy ANSI log.
        return raw.decode("cp1252"), "cp1252"


def parse_journal(
    text: str,
    *,
    symbol: str | None = None,
    assume_unreported_zero: bool = False,
    single_run_confirmed: bool = False,
) -> dict[str, Any]:
    lines = text.splitlines()
    detected_symbols = sorted(
        {
            match.group("symbol")
            for line in lines
            for match in SYMBOL_PREFIX_RE.finditer(line)
        },
        key=str.casefold,
    )
    summary_values: dict[str, list[tuple[int, int, int]]] = {
        "absent": [],
        "discarded": [],
    }
    daily_values: list[dict[str, Any]] = []
    daily_all_discarded: list[str] = []
    history_start: list[str] = []
    agent_real_start: list[str] = []
    diagnostic_lines: list[str] = []

    for line_number, line in enumerate(lines, start=1):
        if not _line_matches_symbol(line, symbol):
            continue

        match = HISTORY_START_RE.search(line)
        if match:
            history_start.append(match.group("date"))
        match = AGENT_REAL_START_RE.search(line)
        if match:
            agent_real_start.append(match.group("date"))

        low = line.casefold()
        if "all the real ticks discarded within a day" in low:
            daily_all_discarded.append(line.strip())

        daily = DAILY_RE.search(line)
        if daily:
            daily_values.append(
                {
                    "line_number": line_number,
                    "kind": daily.group("kind").casefold(),
                    "minutes": int(daily.group("count")),
                    "total_minute_bars": int(daily.group("total")),
                    "line": line.strip(),
                }
            )
            diagnostic_lines.append(line.strip())
            continue

        summary = SUMMARY_RE.search(line)
        if summary:
            kind = summary.group("kind").casefold()
            count = int(summary.group("count"))
            total = int(summary.group("total"))
            summary_values[kind].append((line_number, count, total))
            diagnostic_lines.append(line.strip())

    chosen: dict[str, dict[str, int] | None] = {}
    conflicts: dict[str, bool] = {}
    for kind, entries in summary_values.items():
        unique = {(count, total) for _, count, total in entries}
        conflicts[kind] = len(unique) > 1
        if entries and not conflicts[kind]:
            line_number, count, total = entries[-1]
            chosen[kind] = {
                "minutes": count,
                "total_minute_bars": total,
                "line_number": line_number,
                "occurrences": len(entries),
            }
        else:
            chosen[kind] = None

    absent = chosen["absent"]
    discarded = chosen["discarded"]
    totals = {
        item["total_minute_bars"]
        for item in (absent, discarded)
        if item is not None
    }
    total_conflict = len(totals) > 1

    missing_categories: list[str] = []
    if absent is None:
        missing_categories.append("absent")
    if discarded is None:
        missing_categories.append("discarded")

    report: dict[str, Any] = {
        "parser_schema": "MT5_TESTER_JOURNAL_AUDIT_0.1",
        "symbol_filter": symbol,
        "symbols_detected": detected_symbols,
        "journal_line_count": len(lines),
        "history_ticks_data_begins_from": history_start[-1] if history_start else None,
        "history_ticks_data_begins_from_all": history_start,
        "agent_real_ticks_begin_from": agent_real_start[-1] if agent_real_start else None,
        "agent_real_ticks_begin_from_all": agent_real_start,
        "run_summary": {
            "real_ticks_absent": absent,
            "real_ticks_discarded": discarded,
            "missing_categories": missing_categories,
            "category_conflicts": conflicts,
            "total_minute_bar_conflict": total_conflict,
        },
        "daily_diagnostics": daily_values,
        "all_real_ticks_discarded_daily_lines": daily_all_discarded,
        "diagnostic_lines": diagnostic_lines,
        "assume_unreported_zero": assume_unreported_zero,
        "single_run_confirmed": single_run_confirmed,
    }

    if absent is None and assume_unreported_zero and not conflicts["absent"]:
        absent = {"minutes": 0, "total_minute_bars": None, "assumed_zero": True}
    if discarded is None and assume_unreported_zero and not conflicts["discarded"]:
        discarded = {"minutes": 0, "total_minute_bars": None, "assumed_zero": True}

    if symbol is None and len(detected_symbols) == 0:
        report["coverage_status"] = "SYMBOL_NOT_IDENTIFIABLE_REQUIRE_FILTER"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif symbol is None and len(detected_symbols) > 1:
        report["coverage_status"] = "MULTIPLE_SYMBOLS_REQUIRE_FILTER"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif symbol is not None and detected_symbols and symbol.casefold() not in {
        detected.casefold() for detected in detected_symbols
    }:
        report["coverage_status"] = "REQUESTED_SYMBOL_NOT_FOUND"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif conflicts["absent"] or conflicts["discarded"] or total_conflict:
        report["coverage_status"] = "CONFLICTING_JOURNAL_TOTALS"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif any(len(entries) > 1 for entries in summary_values.values()):
        report["coverage_status"] = "REPEATED_RUN_SUMMARY_LINES"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif chosen["absent"] is None and chosen["discarded"] is None and not assume_unreported_zero:
        report["coverage_status"] = "NO_RUN_LEVEL_TICK_CLASSIFICATION_FOUND"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif chosen["absent"] is None and not assume_unreported_zero:
        report["coverage_status"] = "ABSENT_MINUTE_SUMMARY_NOT_REPORTED"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    elif chosen["discarded"] is None and not assume_unreported_zero:
        report["coverage_status"] = "DISCARDED_MINUTE_SUMMARY_NOT_REPORTED"
        report["accepted_real_tick_minutes"] = None
        report["accepted_real_tick_minute_share"] = None
    else:
        totals_for_calc = [
            item["total_minute_bars"]
            for item in (absent, discarded)
            if item is not None and item.get("total_minute_bars") is not None
        ]
        if not totals_for_calc:
            report["coverage_status"] = "TOTAL_MINUTE_BAR_COUNT_UNKNOWN"
            report["accepted_real_tick_minutes"] = None
            report["accepted_real_tick_minute_share"] = None
        elif len(set(totals_for_calc)) != 1:
            report["coverage_status"] = "TOTAL_MINUTE_BAR_CONFLICT"
            report["accepted_real_tick_minutes"] = None
            report["accepted_real_tick_minute_share"] = None
        else:
            total = totals_for_calc[0]
            absent_count = absent["minutes"]
            discarded_count = discarded["minutes"]
            generated = absent_count + discarded_count
            accepted = total - generated
            if total <= 0 or absent_count < 0 or discarded_count < 0 or accepted < 0:
                report["coverage_status"] = "INVALID_JOURNAL_MINUTE_COUNTS"
                report["accepted_real_tick_minutes"] = None
                report["accepted_real_tick_minute_share"] = None
            elif not single_run_confirmed:
                report["coverage_status"] = "SINGLE_RUN_CONFIRMATION_REQUIRED"
                report["accepted_real_tick_minutes"] = None
                report["accepted_real_tick_minute_share"] = None
            else:
                report["coverage_status"] = (
                    "CALCULATED_WITH_OPERATOR_ASSUMPTION"
                    if assume_unreported_zero and missing_categories
                    else "CALCULATED_FROM_RUN_SUMMARY_LINES"
                )
                report["total_minute_bars"] = total
                report["real_ticks_absent_minutes"] = absent_count
                report["real_ticks_discarded_minutes"] = discarded_count
                report["generated_tick_minutes"] = generated
                report["accepted_real_tick_minutes"] = accepted
                report["accepted_real_tick_minute_share"] = round(accepted / total, 8)

    report["interpretation_notes"] = [
        "This is a minute-based share, not a share of individual ticks.",
        "The Journal's run-level absent/discarded minute summaries are the source classification for this report.",
        "History Quality is not substituted for the accepted real-tick minute share.",
        "'ticks data begins from' and 'real ticks begin from' are separate Journal markers and are reported separately.",
        "Daily diagnostic lines are not added to run-level totals, avoiding double counting.",
        "A Journal without any identifiable symbol prefix requires an explicit --symbol filter.",
        "A multi-symbol Journal requires an explicit exact --symbol filter.",
        "Repeated run-level summary lines are treated as ambiguous; pass one complete per-run Journal file.",
        "A coverage percentage is withheld unless --confirm-single-run is explicitly supplied after manual review of the complete Journal.",
        "No missing category is silently treated as zero unless --assume-unreported-zero was explicitly supplied.",
    ]
    return report


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Parse MT5 Strategy Tester Journal real-tick absent/discarded minute summaries."
    )
    parser.add_argument("journal", type=Path, help="Path to a saved Strategy Tester or agent Journal")
    parser.add_argument("--symbol", help="Exact symbol filter, including any broker suffix, e.g. EURUSD.a")
    parser.add_argument(
        "--confirm-single-run",
        action="store_true",
        help="Confirm that this file is the complete Journal for exactly one Strategy Tester run.",
    )
    parser.add_argument(
        "--assume-unreported-zero",
        action="store_true",
        help="After manually verifying the complete Journal, treat a missing absent/discarded summary category as zero.",
    )
    parser.add_argument("--output", type=Path, help="Write the JSON audit report to this path")
    args = parser.parse_args()

    try:
        raw = args.journal.read_bytes()
        text, encoding = decode_journal_bytes(raw)
    except OSError as exc:
        print(f"ERROR: cannot read Journal: {exc}", file=sys.stderr)
        return 2

    report = parse_journal(
        text,
        symbol=args.symbol,
        assume_unreported_zero=args.assume_unreported_zero,
        single_run_confirmed=args.confirm_single_run,
    )
    report["source_file"] = str(args.journal)
    report["source_sha256"] = hashlib.sha256(raw).hexdigest()

    serialized = json.dumps(report, indent=2, ensure_ascii=False)
    if args.output:
        try:
            args.output.parent.mkdir(parents=True, exist_ok=True)
            args.output.write_text(serialized + "\n", encoding="utf-8")
        except OSError as exc:
            print(f"ERROR: cannot write output report: {exc}", file=sys.stderr)
            return 2
    print(serialized)
    return 0 if report["coverage_status"] in (
        "CALCULATED_FROM_RUN_SUMMARY_LINES",
        "CALCULATED_WITH_OPERATOR_ASSUMPTION",
    ) else 1


if __name__ == "__main__":
    raise SystemExit(main())
