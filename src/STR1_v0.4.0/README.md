# STR-01 v0.4.0 — Versioned source snapshot

**Status:** Engineering candidate, not compiled or released  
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
- Temporary disconnection or history-sync errors hold the cursor; the same uncommitted interval is retried after readiness returns.
- History timeout and buffer saturation cannot be accepted as a clean partial range.
- Raw tick flags and Bid/Ask values are retained, with side-specific flag/value quality labels and unknown-bit mask.
- Summary and poll schemas include quality, connection and recovery counters.
- Exness-only runtime/exporter profile gate.

## Not yet verified

- No MetaEditor compilation has been run against these files.
- No MT5 native tests have been executed against this candidate.
- No v0.4.0 EX5 binaries exist in this folder.
- Recovery behavior has not yet been exercised in Exness DEMO.
- SHA-256 and immutable release manifest remain outstanding.

Do not install or distribute this source as a compiled EA. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked.
