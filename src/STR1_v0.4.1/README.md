# STR-01 Observer v0.4.1 — Tickmill DEMO successor

**Build ID:** `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`  
**Branch:** `feature/str01-v0.4.1-tickmill-demo`  
**Status:** Source candidate; not compiled, natively tested or run on Tickmill  
**Scope:** Tickmill MT5 DEMO only; EURUSD family only  
**Mode:** Read-only observer; no trade execution or position management  
**Schema:** `STR1_SCHEMA_4.1` (feature stream adds total lookback horizon in milliseconds)

The active source files are stored under `src/STR1_v0.4.1/`. The original `src/STR1_v0.4.0/` tree remains a separate, historical, unrun source snapshot.

## Scope and profile safety

- Only `TICKMILL_DEMO` is accepted.
- Exact `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` pins are mandatory; comparison is byte-for-byte, including case and whitespace.
- Account mode must be DEMO.
- Company identity and EURUSD-family symbol prefix are checked.
- Unselected, unsupported, REAL and CONTEST profiles fail closed.
- The EA and exporter contain no order/position-execution features.
- No v0.4 Exness DEMO runtime was performed; no such dataset exists.

## Reused collector engineering

- Connection and symbol-synchronization-aware polling.
- Frozen parent-range upper bounds and retry semantics.
- Recursive, disjoint, whole-millisecond splitting.
- Fixed 150,000-element CopyTicksRange leaf receiving arrays.
- Separate bounded parent aggregate with remaining-capacity reservation.
- Per-poll request count, recursion depth and aggregate tick limits.
- Active-millisecond cursor-cap enforcement and prefix reconciliation.
- Side-specific BID/ASK flag/value telemetry with raw data preservation.
- Bounded historical exporter with explicit incomplete status.

## Current verification status

- Static broker-profile/source edits: completed in the current branch.
- Full source/include and CSV/schema static audit: complete (13 files; schema 4.1; 160 source-authored assertions).
- MetaEditor compile of EA, exporter and native test: NOT RUN.
- Native execution of 160 assertions across 20 test functions: NOT RUN.
- `InpMaxFeatureHorizonMs` defaults to 0 (uncalibrated), blocking quality candidates until calibrated; `InpEvaluateResearchSignals` defaults OFF. Read-only quote collection remains available.
- Tickmill DEMO runtime/recovery and CopyTicksRange reconciliation: NOT RUN.
- EX5 binary, SHA-256 provenance and release package: NOT AVAILABLE.
- Community/live approval: NOT APPROVED.

The full implementation and test plan is [here](../../docs/V0.4.1_TICKMILL_DEMO_OBSERVER_SPEC_2026-11-15.md). The full static source/schema audit is [here](STATIC_SOURCE_AUDIT_2026-11-15.md). Keep MT5 Algo Trading OFF and leave the EA's Allow Algo Trading setting unchecked.
