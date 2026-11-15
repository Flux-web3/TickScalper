> **Historical source-only audit — superseded 15 November 2026:** This report audits the original v0.4.0 source snapshot and its former Exness-DEMO-only profile. The project owner confirms v0.4.0 was never run on Exness DEMO. No v0.4.0 Exness runtime capture, export or test result exists. The Exness-only runtime plan is cancelled. This report is not compiler or runtime evidence. The active Tickmill successor is [v0.4.1](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo), with its current static review at [TICKMILL_PIVOT_SOURCE_REVIEW_2026-11-15.md](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/src/STR1_v0.4.1/TICKMILL_PIVOT_SOURCE_REVIEW_2026-11-15.md). Completed v0.3.0 Exness evidence remains separate and immutable.

---

# STR-01 v0.4.0 — Static source audit

**Audit date:** 13 November 2026  
**Branch:** `feature/str01-v0.4.0`  
**Reviewed source snapshot:** `c00bc391a51daa4df9faf70518de89f1fea08eb1`  
**Disposition:** Static source review passed; compiler, native execution and runtime gates remain OPEN. This is not a release approval.

## 1. Source scope

The audit covered all 13 `.mq5` and `.mqh` files under `src/STR1_v0.4.0/MQL5/`: the EA, exporter, native test script and all 10 support/include files. The v0.3.0 evidence, source and compiled binaries remain a separate archive and were not patched.

## 2. Static checks and results

| Check | Result |
|---|---:|
| MQL5 source/include files scanned | 13 |
| Unbalanced delimiters or unterminated string/comment constructs | 0 |
| Unresolved project-local includes | 0 |
| Custom `Str1*` call names | 40 |
| Matching custom `Str1*` definitions | 40 |
| EA `g_*` global references | 113 |
| Matching EA global declarations | 113 |
| Undeclared EA globals | 0 |
| EA/exporter row-writer vs header field-count mismatches | 0 of 10 |
| Native header-width assertion mismatches | 0 of 10 |
| Native test assertions in source | 115 |
| Test functions missing from `OnStart()` | 0 |
| Trading/position-execution API matches in EA/exporter | 0 |

The ten CSV writer/header widths are:

| Stream | Writer fields | Header fields |
|---|---:|---:|
| EA events | 34 | 34 |
| EA raw quotes | 36 | 36 |
| EA callbacks | 21 | 21 |
| EA features | 40 | 40 |
| EA polls | 36 | 36 |
| EA snapshot | 16 | 16 |
| EA run summary | 62 | 62 |
| Export ticks | 23 | 23 |
| Export chunks | 20 | 20 |
| Export summary | 23 | 23 |

The test source has 18 test functions; all 18 are called by `OnStart()`. The 115 assertions are authored but have **not** been executed in MT5.

## 3. Collector and memory-bound review

### Fixed receiving buffers

Both CopyTicksRange destinations are fixed-size arrays:

- EA: `MqlTick g_range_chunk[STR1_RANGE_BUFFER_CAPACITY]`
- Exporter: `MqlTick g_ticks[STR1_RANGE_BUFFER_CAPACITY]`
- `STR1_RANGE_BUFFER_CAPACITY = 150000`

Both programs reject a configured leaf threshold above the static array size. Neither CopyTicksRange leaf destination is passed to `ArrayResize()`. MetaQuotes documents that CopyTicksRange supports static or dynamic arrays; when a static destination is too small it returns as much as fits and sets `ERR_HISTORY_SMALL_BUFFER` (4407). A full/threshold-full leaf is split at whole-millisecond boundaries.

References: [MetaQuotes — CopyTicksRange](https://www.mql5.com/en/docs/series/copyticksrange) and [MetaQuotes — ArrayResize](https://www.mql5.com/en/docs/array/arrayresize).

### Aggregate interval

The EA parent interval is assembled into a separate dynamic array. Its logical record count is checked against `InpRangeMaxTotalTicks` before every append. The ArrayResize reserve parameter is `InpRangeMaxTotalTicks-new_total`, keeping the physical reservation within the same total cap.

### Current defaults and validation ceilings

| Control | Default | Validation ceiling |
|---|---:|---:|
| EA leaf threshold | 150,000 | Static array capacity: 150,000 |
| EA aggregate tick cap | 500,000 | 2,000,000 |
| EA CopyTicksRange calls per parent poll | 256 | 10,000 |
| EA recursive split depth | 64 | Hard-coded guard |
| Exporter leaf threshold | 150,000 | Static array capacity: 150,000 |
| Exporter recursive split depth | 32 | 64 |
| Exporter total CopyTicksRange calls | 10,000 | 100,000 |

An indivisible same-millisecond group that exceeds the configured leaf threshold fails closed or marks the export incomplete; it is never divided across child ranges.

## 4. Recovery and cursor checks

- Connection and symbol synchronization are sampled around each EA CopyTicksRange leaf.
- Any observed connection/symbol transition during a parent poll—including between child leaves—invalidates that parent attempt.
- A failed retry cannot shorten the frozen inclusive upper bound; it waits until the latest synchronized quote reaches that bound.
- All recursive leaves must assemble and pass ordering/range validation before cursor-prefix reconciliation and append.
- The active-millisecond cursor refuses an additional sibling once its configured group cap is full; a later millisecond starts a new group.
- Unresolved recovery at removal is reported as `INCOMPLETE_DATA_RECOVERY`, not `VALID_COMPLETE`.
- The poll-level API error field is declared, reset at the start of the parent scan and updated from each leaf result.

These are source-level findings, not proof of runtime behaviour.

## 5. Read-only and broker scope

The EA and exporter were scanned for `OrderSend`, `OrderSendAsync`, `OrderModify`, `OrderDelete`, `PositionOpen`, `PositionClose`, `CTrade`, `MqlTradeRequest` and `MqlTradeResult`. No matches were found. v0.4.0 is scoped to Exness DEMO and EURUSD family only; Tickmill remains deferred.

Keep MT5 Algo Trading OFF and the EA's “Allow Algo Trading” permission unchecked. A text scan is not a formal safety proof; compiled artifacts and runtime settings still require review.

## 6. Defects corrected during this audit

1. The parent-poll last API error was referenced after an intermediate cleanup removed its declaration/assignment. Its declaration, per-leaf update and per-parent reset are restored.
2. A connection transition between recursive child requests could escape a leaf-only stability check. A parent-poll transition guard and native fixture now reject the whole interval.
3. The cursor could attempt a same-millisecond append beyond its group cap. The append guard now rejects it without growing the group; tests cover rejection and later-millisecond reset.
4. Dynamic CopyTicksRange receiving arrays did not provide a hard leaf memory bound. Both destinations are now static 150,000-element arrays.
5. The aggregate ArrayResize reserve was corrected to reserve only the remaining portion of its configured maximum.

## 7. Release gates still open

- MetaEditor compilation of the EA, exporter and native test script, recording the exact MetaEditor About/compiler build.
- Full compile transcripts for all three MQ5 files; zero errors and zero warnings required.
- Execute all 115 native assertions in MT5 and inspect every failure/warning.
- Controlled Exness Standard DEMO tests for ordinary polling, forced buffer split, empty child intervals, timeout/retry, disconnect/reconnect, between-leaf transitions, active-millisecond prefix overlap/change and fail-closed limits.
- Capture at least 45–60 minutes after ARMED and compare the exact interval with CopyTicksRange.
- Review the 86 v0.3.0 flag/value observations against v0.4.0 telemetry without dropping or normalizing records.
- Generate source-tree, EX5 and release ZIP SHA-256 provenance; map every runtime run to exact source revision, EX5 hash, preset/config ID and terminal/compiler build.
- Complete privacy, redaction and read-only configuration review; obtain explicit owner approval before any community package.

**Keep this branch as a draft source candidate only. Do not install or distribute it as a release, and do not ask the community to test it until every internal gate passes.**
