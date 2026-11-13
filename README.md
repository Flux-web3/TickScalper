# TickScalper — STR-01 Observer

**Current project status:** v0.3.0 evidence round archived; v0.4.0 source candidate under development (not compiled)  
**Repository visibility:** Private  
**Instrument:** EURUSD family (current test symbol EURUSDm)  
**Broker scope:** Exness Standard MT5 DEMO only  
**Program mode:** read-only observer

## What this repository contains

This repository preserves the STR-01 MT5 tick-data observer source, immutable release snapshots, owner-side evidence and engineering audits. The observer records quote, callback, polling, feature and run telemetry for market-data research.

STR-01 is **not a trading bot or an automated trading strategy**. It must not place, modify or close orders or manage positions. Keep the MT5 Algo Trading toolbar switch OFF and the EA's “Allow Algo Trading” permission unchecked during every observer test.

## Current decision — 13 November 2026

**v0.3.0 is retained as an internal evidence baseline. Do not distribute it to the community.** All five original evidence deliverables and the additional Run C historical export have been received and reconciled. The investigation is complete, but the collector has unresolved data-integrity behaviour and is not a community-test release.

The current development target is **STR-01 v0.4.0**. A versioned, source-only candidate is being developed on branch [`feature/str01-v0.4.0`](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.0), under `src/STR1_v0.4.0/MQL5/`. The source has passed static structural/schema/safety checks, including fixed-size 150,000-tick receiving buffers, active-millisecond cursor-cap enforcement and parent-poll rejection after any observed between-leaf connection transition, but has **not** been compiled or natively tested. The native test source contains 115 assertions that have not yet run in MT5. Static checks also confirm the poll-level API error tracker resolves to a declaration and assignment; this is not compiler validation. It has no EX5 binaries and is not approved for installation or distribution.

| Gate | v0.3.0 outcome |
|---|---|
| Evidence receipt — Tasks 1–5 plus Run C | Complete |
| MetaEditor compile results | 0 errors / 0 warnings for EA, exporter and native-test script; explicit MetaEditor About build still unverified |
| MT5 native tests | 43 passed / 0 failed |
| Run A history reconciliation | PASS — 665/665 exact rows |
| Run B history reconciliation | Three additional history records absent from live capture; likely reconnect/backfill gap |
| Run C history reconciliation | PASS — 1,311/1,311 exact rows |
| Tick flag/value consistency | Not certified — 86 records across Runs A/B/C require explicit quality handling |
| Binary provenance | EX5 files received; SHA-256 and exact runtime source/binary mapping remain open |
| v0.3.0 community pilot | **NO-GO** |
| v0.4.0 community pilot | Not authorised; only after internal release gates pass |

See the [final v0.3.0 reconciliation and iteration decision](evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md) for exact findings and [the v0.4.0 specification](docs/V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md) for engineering requirements.

## Key findings that drive v0.4.0

- Run B's later historical export contains three distinct quote records absent from the live raw CSV shortly after two logged terminal disconnect/reconnect events. The collector marked cursor-only polls CLEAN and did not explicitly backfill after reconnect.
- After restoring those Run B intermediate ticks, 52 records across Runs A and B remain with the documented BID-change flag set while Bid is unchanged from the prior history record. Run C adds 34 similar cases. Its 1,311 raw rows match its range export exactly.
- These findings are evidence of collector/history and flag/value handling gaps; they do not establish deliberate broker withholding or prove feed corruption. Preserve all original tick fields and investigate without altering historical files.

## Repository map

- `docs/` — v0.3.0 archived testing protocol and v0.4.0 engineering specification.
- v0.4.0 working source is tracked separately on the `feature/str01-v0.4.0` branch.
- `releases/` — immutable release packages, source snapshots, compiled outputs (when available) and manifests.
- `evidence/project-owner/` — owner-side compile, test, log and runtime evidence.
- `evidence/<TESTER-ID>/<RUN-ID>/` — tester-owned original files for a single capture.
- `evidence/_TEMPLATE/` — session metadata template.
- `audit/` — validation, reconciliation and review findings.

Start with:
1. [Current testing protocol](docs/TESTING_PROTOCOL.md)
2. [v0.4.0 next-iteration specification](docs/V0.4.0_NEXT_ITERATION_SPEC_2026-11-13.md)
3. [How to upload evidence](docs/GITHUB_WORKFLOW.md)
4. [Security rules](SECURITY.md)

## Canonical project instructions

- [Notion — STR-01 MT5 Setup & First Validation](https://app.notion.com/p/4131ae148ede81ed87e5de61fc5811cd)
- [Notion — STR-01 Stage 1 Data Reality Gate & v0.3 Observer Specification](https://app.notion.com/p/4141ae148ede818fab36d009d3f48c71)

The Notion pages govern tester procedures and acceptance criteria. The repository preserves versioned files and evidence. When they conflict, stop and reconcile the documents rather than silently choosing one.

## Safety and privacy

- Use Exness Standard MT5 DEMO only; Tickmill comparison is deferred.
- Use the EURUSD family only and record the exact chart symbol including any suffix.
- Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked.
- Do not place manual trades during observer testing.
- Never upload passwords, investor passwords, account numbers, identity documents, email addresses or private account credentials.
- Redact account login identifiers from screenshots before external sharing. The private owner evidence contains screenshots with a demo-account login identifier.
- Use a unique pseudonymous Tester ID; do not use a person's name as the ID.
- Preserve original CSVs and logs unchanged. Do not merge sessions or fabricate missing files.
