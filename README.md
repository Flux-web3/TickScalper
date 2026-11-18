# Current owner direction — execution-first validation — 18 November 2026

The repository contains separate research and execution workstreams. Do not mix their binaries or test evidence.

1. **Read-only observer:** STR-01 v0.4.2 remains in [PR #8](https://github.com/Flux-web3/TickScalper/pull/8). It collects market data only; it is not the execution EA.
2. **Historical-data coverage probe:** the separate no-trade MT5 Strategy Tester probe remains in [PR #9](https://github.com/Flux-web3/TickScalper/pull/9). It is not the E0 execution test.
3. **E0 mechanical DEMO execution:** [PR #10](https://github.com/Flux-web3/TickScalper/pull/10) is the original harness baseline. [PR #14](https://github.com/Flux-web3/TickScalper/pull/14) contains the latest close-retry, exposure-enumeration and related safety hardening. Use PR #14's tested source/build, not an older PR #10 artifact.
4. **E1/E2 shared execution and risk foundation:** [PR #13](https://github.com/Flux-web3/TickScalper/pull/13) contains the shared TradeIntent/execution/risk layer. PR #14 is stacked on that branch.

## Latest verified source/build

- PR #14 tested code head: `8b42aea0fa255c75772b43b4ea415cb866ff354a`.
- E0 source-policy: **52/52 passed**, [run 44373681266](https://github.com/Flux-web3/TickScalper/actions/runs/44373681266).
- E1/E2 source-policy: **75/75 passed**, [run 44373681358](https://github.com/Flux-web3/TickScalper/actions/runs/44373681358).
- Native MetaEditor / MT5 5.0.0.6325 compiled the E0 harness and E1/E2 no-trade probe with **0 errors / 0 warnings**, [run 44373687489](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489).
- E0 EX5 SHA-256: `13042DE711A0D87AF5E7B05266647339A97AA9C82AF356902718A9C285979887`.
- E1/E2 probe EX5 SHA-256: `3644AB2EDEF2F531237114473170AEBB5A528C84A1E3EB87C9C2FCF3E0AB62E3`.
- [Build artifact 14460626299](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489/artifacts/14460626299); artifact ZIP SHA-256: `cc10305d2d3ba438ff9bcce0d4c686018fef63bf2ba42a3d7dcf878eeb5418ac`. All 11 manifest entries were independently hash/size verified.

PR #10, #13 and #14 are open and unmerged. No execution branch is promoted to `main`.

## Immediate next test

The next action is an **unarmed metadata-only preflight** in the actual Tickmill-Demo MT5 terminal, separately on EURUSD and XAUUSD. Keep MT5 Algo Trading OFF, keep the EA's Allow Algo Trading option unchecked, and set `InpArmExecution=false`. Expected result: `READY_UNARMED`, separate events/summary CSVs, and no order/deal/position. The terminal test has **not** yet been run.

Upload the two CSVs, saved `.set` inputs, complete Experts/Journal logs, screenshots and short run notes to:

`evidence/project-owner/runtime-execution-e0/<TESTER-ID>/<RUN-ID>/`

Follow [docs/GITHUB_WORKFLOW.md](docs/GITHUB_WORKFLOW.md) for the exact upload contents and path. Do not run BUY/SELL until the actual symbol contract/cost data are reviewed and the owner approves separate risk inputs.

**Safety boundary:** E0 is a mechanical test harness, not the STR-01 alpha strategy. No profitability or LIVE execution is proven. LIVE trading and community distribution are not approved.

---

# TickScalper — STR-01 observer lineage and current test tracks

**Current project status:** v0.3.0 Exness evidence is archived; v0.4.0 is an unrun historical source snapshot; v0.4.1 is the predecessor observer candidate; v0.4.2 is the current read-only observer candidate on Draft PR #8; the separate one-shot Tickmill DEMO execution harness is source-only on Draft PR #10. PR #9 separately covers Strategy Tester historical coverage. None of these PRs is merged or a community release.  
**Repository visibility:** Private  
**Execution-validation instruments:** EURUSD and XAUUSD, tested concurrently in separate harness instances; capture exact account-specific Market Watch symbols and suffixes. The read-only v0.4.2 observer remains EURUSD-family only.  
**Account profiles:** v0.4.2 observer — Tickmill LIVE primary, DEMO separately labelled; v0.1.0 execution harness — Tickmill DEMO only; Exness v0.3.0 — historical archive only.  
**Program mode:** read-only observer

## What this repository contains

This repository preserves the STR-01 MT5 tick-data observer source, immutable release snapshots, owner-side evidence and engineering audits. The observer records quote, callback, polling, feature and run telemetry for market-data research.

The **v0.4.2 observer build** is not a trading bot and must not place, modify or close orders or manage positions. The intended STR-01 strategy is a trade-executing strategy, but its complete execution integration is not yet implemented. Keep the MT5 Algo Trading toolbar switch OFF and the EA's “Allow Algo Trading” permission unchecked during every observer test.

## Current decision — 15 November 2026

**v0.3.0 remains an internal, immutable historical evidence baseline. Do not distribute it to the community.** Its completed Exness DEMO Runs A/B/C are not Tickmill calibration and are not modified by this pivot.

**Corrected v0.4.0 history:** the owner confirms STR-01 v0.4.0 was never run on Exness DEMO. No v0.4.0 Exness runtime capture, session or exporter output exists. The merged v0.4.0 source on `feature/str01-v0.4.0` is preserved as an unrun historical source snapshot, not an Exness test result. Its old Exness runtime plan is superseded.

**Historical predecessor:** STR-01 v0.4.1 Tickmill LIVE-first (DEMO retained) observer candidate remains on [Draft PR #7](https://github.com/Flux-web3/TickScalper/pull/7), branch [`feature/str01-v0.4.1-tickmill-demo`](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo), with dedicated source tree `src/STR1_v0.4.1/MQL5/`. It is retained as the predecessor/base for v0.4.2 and is not the current observer candidate.

**Current read-only observer candidate:** STR-01 v0.4.2 is in [Draft PR #8](https://github.com/Flux-web3/TickScalper/pull/8), branch [`feature/str01-v0.4.2-inputs-dropdown`](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.2-inputs-dropdown), Build ID `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`. The observer remains read-only and is not approved for community distribution. Its 17 Nov compile/native-test/observer evidence is summarized in `src/STR1_v0.4.2/README.md` and the release manifest; unresolved release gates remain tracked in PR #8 and Notion Page 18.

**Separate DEMO execution candidate:** the strategy-independent one-shot harness supporting EURUSD and XAUUSD is in [PR #10 — Ready for Review](https://github.com/Flux-web3/TickScalper/pull/10). Its EX5 has passed native MetaEditor compile (0 errors / 0 warnings); the actual Tickmill-Demo terminal and broker order-cycle acceptance is still pending. Its safe attach default is unarmed; explicit supervised DEMO arming remains available once broker-specific costs and risk inputs are confirmed. It is not approved for community distribution.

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

See the [final v0.3.0 reconciliation](evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md), [current v0.4.2 observer candidate](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.2-inputs-dropdown/src/STR1_v0.4.2), [strategy-to-execution contract](docs/STRATEGY_EXECUTION_CONTRACT_v0.1.0.md), [DEMO execution test plan](docs/DEMO_EXECUTION_TEST_PLAN_v0.1.0.md), and [community tester onboarding](docs/COMMUNITY_TESTER_ONBOARDING_TICKMILL_IB.md).

## Key findings that drive v0.4.0

- Run B's later historical export contains three distinct quote records absent from the original on-session raw CSV shortly after two logged terminal disconnect/reconnect events. The collector marked cursor-only polls CLEAN and did not explicitly backfill after reconnect.
- After restoring those Run B intermediate ticks, 52 records across Runs A and B remain with the documented BID-change flag set while Bid is unchanged from the prior history record. Run C adds 34 similar cases. Its 1,311 raw rows match its range export exactly.
- These findings are evidence of collector/history and flag/value handling gaps; they do not establish deliberate broker withholding or prove feed corruption. Preserve all original tick fields and investigate without altering historical files.

## Repository map

- `docs/` — current execution/onboarding procedures and repository testing protocol; v0.4.2 observer specifications are in Draft PR #8; v0.4.1 predecessor specifications remain in Draft PR #7.
- Original v0.4.0 source is retained as an unrun historical snapshot on `feature/str01-v0.4.0`; v0.4.1 is the predecessor on `feature/str01-v0.4.1-tickmill-demo`; the current read-only observer candidate is v0.4.2 on `feature/str01-v0.4.2-inputs-dropdown`.
- `releases/` — immutable release packages, source snapshots, compiled outputs (when available) and manifests.
- `evidence/project-owner/` — owner-side compile, test, log and runtime evidence.
- `evidence/<TESTER-ID>/<RUN-ID>/` — tester-owned original files for a single capture.
- `evidence/_TEMPLATE/` — session metadata template.
- `audit/` — validation, reconciliation and review findings.

Start with:
1. [Current testing protocol](docs/TESTING_PROTOCOL.md)
2. [Current v0.4.2 observer candidate and specifications](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.2-inputs-dropdown/src/STR1_v0.4.2)
3. [DEMO execution plan and strategy-to-execution contract](docs/DEMO_EXECUTION_TEST_PLAN_v0.1.0.md)
4. [Tickmill community tester onboarding and IB registration](docs/COMMUNITY_TESTER_ONBOARDING_TICKMILL_IB.md)
5. [How to upload evidence](docs/GITHUB_WORKFLOW.md)
6. [Security rules](SECURITY.md)

## Canonical project instructions

- [Notion — STR-01 Tickmill LIVE-First Testing Guide](https://app.notion.com/p/4131ae148ede81ed87e5de61fc5811cd)
- [Notion — STR-01 Stage 1 Data Reality Gate & v0.3 Observer Specification](https://app.notion.com/p/4141ae148ede818fab36d009d3f48c71)

The Notion pages govern tester procedures and acceptance criteria. The repository preserves versioned files and evidence. When they conflict, stop and reconcile the documents rather than silently choosing one.

## Safety and privacy

- Current v0.4.2 observation supports both Tickmill MT5 profiles: LIVE is the primary data-collection path; DEMO remains available as an optional, separately labelled profile. The selected profile must match `ACCOUNT_TRADE_MODE`. Exact `ACCOUNT_COMPANY`, `ACCOUNT_SERVER` and EURUSD symbol suffix must be pinned from the terminal.
- Do not run the original v0.4.0 Exness-only source; it is unrun historical lineage, not the active observer.
- The observer is read-only on both DEMO and LIVE. Keep MT5 Algo Trading OFF and “Allow Algo Trading” unchecked; no order or position APIs exist in the observer.
- Preserve DEMO and LIVE quote datasets separately. Tickmill says demo price updates may differ from live and demo does not reproduce slippage. A LIVE observer capture records live-account quotes but does not measure fills or slippage.
- Do not place manual trades during observer testing.
- Never upload passwords, investor passwords, account numbers, identity documents, email addresses or private account credentials.
- Redact account login identifiers from screenshots before external sharing. The private owner evidence contains screenshots with a demo-account login identifier.
- Use a unique pseudonymous Tester ID; do not use a person's name as the ID.
- Preserve original CSVs and logs unchanged. Do not merge sessions or fabricate missing files.
