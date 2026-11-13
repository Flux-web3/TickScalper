# STR-01 v0.4.0 — Versioned source snapshot

**Status:** Source candidate under development; not compiled, natively tested or released  
**Scope:** Exness Standard MT5 DEMO only; EURUSD family only  
**Mode:** Read-only observer; no trade execution or position management  
**Schema:** STR1_SCHEMA_4.0

This directory is the versioned v0.4.0 working source. It is kept separate from the archived v0.3.0 source/binary evidence.

## Contents

- `MQL5/Experts/TickScalper_STR1.mq5` — observer EA source
- `MQL5/Scripts/STR1_CopyTicksRange_Export.mq5` — historical range exporter
- `MQL5/Scripts/STR1_NativeTests.mq5` — native MT5 synthetic-data test script
- `MQL5/Include/TickScalper/` — complete include support tree

## Engineering changes in this candidate

- Per-poll `TERMINAL_CONNECTED` and `SymbolIsSynchronized()` checks.
- Bounded `CopyTicksRange()` scans from the last accepted cursor to a frozen latest-tick upper bound; active-millisecond prefix is reconciled before any append.
- Recursive, non-overlapping inclusive millisecond splitting when a leaf buffer saturates, with bounds for leaf capacity, aggregate ticks, requests per poll and depth.
- The complete parent interval uses a separate dynamic aggregate whose logical size and reserved capacity are both bounded by `InpRangeMaxTotalTicks`.
- Fixed-size 150,000-element `MqlTick` receiving arrays in both the EA and historical exporter; configured leaf limits above the fixed capacity are rejected, preventing CopyTicksRange from expanding the receiving arrays to an unbounded range.
- The historical exporter applies separate maximum split-depth and total CopyTicksRange-call limits, treats an exactly-full leaf as potentially truncated, and reports actual API calls in its summary.
- The cursor refuses active-millisecond appends after the configured group cap; a later millisecond resets the group.
- A timed-out or failed attempt retains its upper bound for retry; the cursor does not advance until the entire interval is assembled and reconciled.
- Any observed connection/symbol transition between recursive child requests invalidates the whole parent range attempt.
- The parent-poll API error field is explicitly reset and tracked across all recursive leaf requests.
- An unresolved recovery at removal produces `INCOMPLETE_DATA_RECOVERY`, never `VALID_COMPLETE`.
- Temporary disconnection or history-sync errors hold the cursor; the same uncommitted interval is retried after readiness returns.
- History timeout and buffer saturation cannot be accepted as a clean partial range.
- Raw tick flags and Bid/Ask values are retained, with side-specific flag/value quality labels and unknown-bit mask.
- Summary and poll schemas include quality, connection, recovery and range-splitting counters.
- Native test source contains 115 assertions and schema checks, including exporter depth/call limits and exact-full-buffer splitting; the suite has not yet been run in MT5.
- Static checks found balanced source delimiters, resolved local includes, matching writer/header field counts, all custom function/global references resolved and no trading APIs; these are not compiler validation.
- [Dated static source audit](STATIC_SOURCE_AUDIT_2026-11-13.md) records the checks, limits, corrected defects and release gates.
- Exness-only runtime/exporter profile gate.

## Not yet verified

- No MetaEditor compilation has been run against these files.
- No MT5 native tests have been executed against this candidate.
- No v0.4.0 EX5 binaries exist in this folder.
- Recovery behavior has not yet been exercised in Exness DEMO.
- No MetaEditor compile has been performed; no warnings/errors outcome can be claimed.
- SHA-256 and immutable release manifest remain outstanding.

Do not install or distribute this source as a compiled EA. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked.
