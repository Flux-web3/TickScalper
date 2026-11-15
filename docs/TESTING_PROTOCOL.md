# Historical protocol notice — v0.4.0 plan superseded on 15 November 2026

The project owner confirms STR-01 v0.4.0 was never run on Exness DEMO. No v0.4 Exness runtime dataset exists. The Exness-only runtime plan described in this historical branch protocol is cancelled.

**Do not use the Exness v0.4.0 steps below.** The active observer is STR-01 v0.4.1 Tickmill DEMO-only, with source in `src/STR1_v0.4.1/MQL5/` on [feature/str01-v0.4.1-tickmill-demo](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo). It is not compiled, natively tested or run on Tickmill yet.

Current instructions: [Tickmill DEMO testing protocol](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/docs/TESTING_PROTOCOL.md). The original v0.4.0 source branch is retained as unrun historical source lineage. The completed v0.3.0 Exness records remain immutable historical evidence.

---

# STR-01 — Current testing and release protocol

**Status date:** 13 November 2026  
**Current iteration:** v0.3.0 evidence round archived; v0.4.0 source candidate under development (not compiled)  
**Broker scope:** Exness Standard MT5 DEMO only  
**Instrument:** EURUSD family (current symbol EURUSDm)  
**Observer mode:** read-only

## 1. Current project decision

The v0.3.0 evidence-collection round is complete. All five original deliverables and the additional Run C CopyTicksRange export are present and reviewed. However, v0.3.0 is **not approved for community testing**. Preserve it as an internal evidence baseline; do not distribute its EA or ask external testers to run it.

The current development target is STR-01 v0.4.0. A source-only candidate is under development on [feature/str01-v0.4.0](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.0). The engineering requirements and latest source status are in [V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md](V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md). This candidate has not been compiled or run in MT5 and must not be installed or distributed.

## 2. v0.4.0 implementation status (source only)

The feature branch contains a separate source tree with connection-aware CopyTicksRange collection, frozen-range recovery, millisecond-safe recursive splitting, fixed 150,000-element static receiving arrays, leaf/aggregate/request/depth bounds, active-millisecond cursor-cap enforcement, Bid/Ask flag-quality telemetry and a bounded Exness-DEMO-only exporter.

Static review has checked 13 source/include files for balanced delimiters and terminated lexical constructs, resolved all project-local includes, aligned all ten CSV row-writers with their headers and confirmed the 115 native-test assertions are invoked. No trading/position execution APIs were found. The source-only static review does not certify MQL5 compilation.

**Still open:** MetaEditor compilation, native test execution, Exness DEMO runtime/recovery validation, exact source/EX5/ZIP SHA-256 provenance, immutable package generation and project-owner release approval. The v0.4.0 source must not be installed or distributed yet.

## 3. v0.3.0 evidence-round outcome

| Check | Evidence result | Decision |
|---|---|---|
| Tasks 1–5 evidence receipt | All original deliverables received | Complete |
| Compile | EA, exporter and native-test source each recorded 0 errors / 0 warnings | Compile result verified; exact MetaEditor About build still open |
| Native tests | 43 passed / 0 failed | Baseline passes |
| Run A history reconciliation | 665 raw / 665 history; exact match | Pass |
| Run B history reconciliation | 471 raw / 474 history; three extra ticks after connection losses | Continuity gate not passed |
| Run C history reconciliation | 1,311 raw / 1,311 history; exact match | Pass for this uninterrupted interval |
| Flag/value integrity | 42 Run A + 10 Run B + 34 Run C BID-flag/unchanged-Bid observations | Unresolved; must be explicit in next build |
| EX5 provenance | Binaries uploaded; SHA-256 and exact run mapping incomplete | Open |
| v0.3.0 community pilot | Not authorised | No-go |

The full evidence reasoning is in [FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md).

## 3. Scope and safety controls for the next iteration

For v0.4.0 internal testing:
- Use Exness Standard MT5 DEMO only.
- Use the EURUSD family only and record the exact terminal symbol, including broker suffix.
- Do not use a real account or place manual trades.
- Keep the MT5 Algo Trading toolbar switch OFF.
- Leave “Allow Algo Trading” unchecked in the EA Common tab.
- Do not select Tickmill or the TICKMILL_DEMO profile; that comparison is deferred.
- Preserve original evidence and full raw tick flags. Do not edit v0.3.0 CSVs or logs.

STR-01 remains an observer. Order placement, modification, cancellation, position management and execution functionality are outside scope.

## 4. v0.4.0 release-candidate gates

Do not prepare community distribution until all of the following pass:

1. Per-poll connection-state telemetry is implemented; disconnected and syncing intervals cannot be classified as CLEAN.
2. Reconnect recovery performs bounded history backfill from the last accepted cursor and reconciles the full active-millisecond prefix before normal capture resumes.
3. Same-millisecond sibling records, overlapping backfill windows, partial prefixes and retry/timeout behaviour pass deterministic native tests.
4. Bid and Ask flag/value consistency is measured independently. Original tick values and full flag integers are preserved; anomalies receive explicit telemetry and are never silently dropped or rewritten.
5. Existing regression tests remain covered and the expanded native MT5 suite reports zero failures.
6. EA, exporter and test script compile with zero errors and zero warnings in a recorded MetaEditor/compiler build.
7. MT5 terminal build, MetaEditor/compiler build, full compile transcripts and full Experts native-test output are archived.
8. Exact source-tree and compiled EX5 SHA-256 values are recorded in a new immutable release manifest and mapped to each runtime run.
9. A static source review confirms no trading APIs or position-management logic; manual configuration review confirms Algo Trading remains disabled.
10. Internal Exness DEMO captures reach ARMED for 45–60 minutes, stop cleanly and pass schema, counters, queue, file-flush, connection-recovery and CopyTicksRange reconciliation gates.

A summary labelled VALID_COMPLETE is not enough by itself. Missing evidence or unresolved recovery gaps are not PASS.

## 5. Community pilot — only for v0.4.0 after sign-off

The community must not test v0.3.0. The cohort should receive a versioned v0.4.0 release candidate only after the project owner verifies every gate above and approves distribution.

The existing aggregate collection target remains:
- at least five Exness DEMO sessions;
- spread across at least three trading days;
- covering at least three declared market windows;
- each session targeting 45–60 minutes after ARMED.

This is an aggregate evidence-collection floor, not a per-tester quota and not proof of strategy profitability. Each tester must use a unique pseudonymous Tester ID and submit the seven original CSVs, full Experts log and completed session metadata. Do not edit, merge, or rename original capture contents.

Before distribution, the tester pack must include the immutable ZIP, verified source/build and EX5 hashes, tested terminal build, preset, instructions, privacy checklist, upload destination, expected filenames, troubleshooting and stop conditions.

## 6. v0.3.0 records retained for reference

- Evidence folder: [STR1_v0.3.0 owner evidence](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/)
- Historical exports: [Run A, Run B and Run C](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/export/)
- Source and original compiled files: [Original build folder](../evidence/project-owner/runtime-smoke-test/STR1_Original_Build_2026-11-13/)
- Final reconciliation: [Audit and version decision](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md)

The original v0.3.0 release package and manifest are immutable. Any v0.4.0 candidate must have a separate release directory, manifest, hashes and evidence set.
