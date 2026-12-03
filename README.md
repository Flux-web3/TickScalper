# Current owner direction — account-gated DEMO execution validation — 3 December 2026

The repository has separate observer, strategy-research and execution workstreams. Do not mix their binaries or runtime evidence.

## Current execution workstream

- [PR #14](https://github.com/Flux-web3/TickScalper/pull/14) contains the E0 one-shot Tickmill-Demo execution harness and the shared E1/E2 execution/risk hardening stack. It is open and unmerged.
- E0 is a supervised mechanical test tool, not the STR-01 strategy. It can send one DEMO test order only after a separate one-shot arm. For the immediate owner task, use **unarmed** mode only.
- The seven-login allowlist is private source code. E0 requires the tester to type the MT5 login into `InpAccountLoginConfirmation`; it must match the real connected login and the compiled allowlist. E1 checks the same allowlist before new-entry admission. Close and reconciliation paths remain available if the entry gate fails.
- [PR #18](https://github.com/Flux-web3/TickScalper/pull/18) is a separate read-only Integrated DEMO Observer. It cannot place orders.

## Latest verified allowlist build

- Latest CI source revision: `36de6edc3c82c2610dbe0835b2888d65a6b640b1`. MQL5 source files are unchanged from code revision `059f3a5fe8f13dd432e3e01820b5015fd68477ec`; the added change was an E2 allowlist regression assertion.
- Regression tests: E0 source-policy **52/52 PASS**, account-allowlist suite **5/5 PASS**, E1/E2 **81/81 PASS** — **138/138 total**.
- CI push build [47035097393](https://github.com/Flux-web3/TickScalper/actions/runs/47035097393), PR build [47035104680](https://github.com/Flux-web3/TickScalper/actions/runs/47035104680), and E0/E1/E2 source-policy runs [47035104636](https://github.com/Flux-web3/TickScalper/actions/runs/47035104636) / [47035104812](https://github.com/Flux-web3/TickScalper/actions/runs/47035104812): all succeeded.
- Native MetaEditor / MT5 **5.0.0.6368** compiled E0 and the E1/E2 compile probe with **0 errors / 0 warnings**. Both logs report code generation. MetaEditor process exit code 1 is not used alone as the verdict; the workflow checks complete compiler logs, fresh EX5 outputs and hashes.
- E0 `STR1_DemoExecutionHarness.ex5` SHA-256: `1E222146DBFFCB1B3480E46BC5475B278C2973B97C495EECDACAF904A28B265F`.
- E1/E2 compile-probe EX5 SHA-256: `3062BBCA3FD0F2AA77B9C18FDE00F6A8CB1A6AF4415EC11FC9EEB010C9DB6790`.
- Build artifact [15684937534](https://github.com/Flux-web3/TickScalper/actions/runs/47035097393/artifacts/15684937534); outer ZIP SHA-256: `A5B728F0175819FBBBFC39062A9AC0A9381DB54A9A929862EF48D99BB8A99FF1`. All **13/13** manifest entries were independently verified against exact sizes and hashes. The package contains the allowlist source alongside both binaries.

## E3 allowlisted observer build — separate from E0/E1/E2

- PR [#18](https://github.com/Flux-web3/TickScalper/pull/18) is still draft, open and unmerged. The observer is **read-only** and has no broker order-submission or position-management route.
- It requires testers to enter `InpAuthorizedAccountNumber`; the value must match the connected MT5 login and the private allowlist.
- Compiled source commit: `2bdeb23a71d0dc15166219e09c7de92b4ebd71e4`. Later changes through the current PR #18 head are documentation-only.
- CI: [run 46936494423](https://github.com/Flux-web3/TickScalper/actions/runs/46936494423), [artifact 15638310388](https://github.com/Flux-web3/TickScalper/actions/runs/46936494423/artifacts/15638310388). Tests **120/120**, MetaEditor **5/5 targets at 0 errors / 0 warnings**, manifest **38/38** files verified.
- Integrated observer EX5 SHA-256: `043733C25C6957B45A7C3D202AD6A1553576E04273935832767138CAA456FD11`.
- Next: owner-terminal data-only captures on exact EURUSD and XAUUSD symbols, with the typed account login, research evaluation off, approvals false, zeroed intent inputs and zero broker orders/deals/positions. Account pass/reject, E3 bridge runtime, replay and same-symbol lease checks remain open.

## Next required owner steps

1. Repeat unarmed preflight with this exact build on the authorised Tickmill-Demo account, separately for the exact EURUSD and XAUUSD Market Watch symbols. Confirm the typed login matches the connected account; verify READY_UNARMED and zero orders/deals/positions.
2. Test refusal on a non-allowlisted DEMO login if a safe test account is available. Do not alter the allowlist to make a negative test pass.
3. Only after owner review, run the supervised one-shot E0 DEMO BUY/SELL lifecycle tests with distinct Run IDs and Magic Numbers, verified risk/cost inputs, server-side SL, close and full History reconciliation.
4. Run E1/E2 account-ledger, restart, concurrency, risk-boundary and HALT/CLEAR checks. Strategy integration and calibration follow as separate work.

**Not accepted yet:** the allowlist source and binaries have not been validated on the owner's MT5 terminal; E0 BUY/SELL runtime acceptance and E1/E2 runtime acceptance remain open. The current E1/E2 file is a compile probe, not a standalone execution EA. STR-01 strategy execution is not integrated into this package. LIVE use, profitability claims and community trading distribution are **NOT APPROVED**.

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
