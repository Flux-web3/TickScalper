# TickScalper — Current Project Status

**Status date:** 20 November 2026  
**Repository:** private · [Flux-web3/TickScalper](https://github.com/Flux-web3/TickScalper)  
**Product direction:** native MT5/MQL5 tick-scalping EA for EURUSD and XAUUSD, with independent instrument calibration, shared account-risk controls and a central execution layer.

## Current state

The project now has separate observer, strategy-research and execution workstreams. Do not treat their binaries or evidence as interchangeable.

| Workstream | Current state |
|---|---|
| Read-only observer | v0.4.2 remains a separate observer candidate on [PR #8](https://github.com/Flux-web3/TickScalper/pull/8). It does not trade. |
| Historical-data coverage | Separate no-trade Strategy Tester probe on [PR #9](https://github.com/Flux-web3/TickScalper/pull/9). It is not E0 execution acceptance. |
| E0 DEMO harness | Safety-hardened one-shot harness on [PR #10](https://github.com/Flux-web3/TickScalper/pull/10) and [PR #14](https://github.com/Flux-web3/TickScalper/pull/14). Owner submitted an unarmed Tickmill-Demo preflight for EURUSD and XAUUSD on 20 Nov; both identity/attachment checks passed. BUY/SELL order lifecycle is still untested. |
| E1/E2 execution and risk | Shared adapter and account-risk governor on [PR #13](https://github.com/Flux-web3/TickScalper/pull/13), hardened through PR #14. Native compile passed; in-terminal ledger, restart, concurrency and risk-runtime acceptance remain open. |
| STR-01 strategy candidate | Fail-closed candidate module on [PR #15](https://github.com/Flux-web3/TickScalper/pull/15), open/draft/unmerged. CI source-policy suites passed (9/9 candidate; 75/75 E1/E2), and all three native MetaEditor compile targets produced 0 errors / 0 warnings. The compiled synthetic candidate probe has **not** yet been executed inside the owner's MT5 terminal. |

All PRs #7–#15 remain open and unmerged. Their branches are stacked; no PR is a released or community-approved EA. The current candidate build is [CI run 44661945978](https://github.com/Flux-web3/TickScalper/actions/runs/44661945978), artifact [14595234563](https://github.com/Flux-web3/TickScalper/actions/runs/44661945978/artifacts/14595234563). The artifact contains compiled E0, E1/E2 and candidate probes; it is not a production release.

## Owner E0 evidence — 20 November

Evidence is stored at:

`evidence/project-owner/TICKSCALPER DEMO PREFLIGHT/runtime-execution-e0/`

Both symbol runs recorded `READY_UNARMED`, `InpArmExecution=false`, `NOT_ARMED_NO_TRADE`, and zero order/deal/position identifiers. This proves unarmed Tickmill-Demo identity and attachment only. It does not prove negative preflight coverage, broker order placement/close, flat-history reconciliation, E1/E2 runtime or strategy performance.

The runbook's exact folder layout, evidence inventory and remaining gates are in [docs/GITHUB_WORKFLOW.md](docs/GITHUB_WORKFLOW.md) and [the current test/release protocol](docs/CURRENT_TESTING_AND_RELEASE_PROTOCOL_2026-11-20.md).

## Next gates

1. Run `STR1_StrategyCandidate_CompileProbe.ex5` in the owner MT5 terminal and preserve the Experts output. Require `failed=0` and `STR-01 CANDIDATE TESTS: ALL PASSED`.
2. Replay separate Tickmill DEMO EURUSD and XAUUSD quote captures through the candidate; review tick flags and collector quality independently per profile.
3. Complete E0 negative tests and the supervised paired DEMO BUY/SELL lifecycle, including stops, costs, fills, closes and history-to-flat reconciliation.
4. Run E1/E2 terminal ledger, restart/crash, same-host concurrency, risk-boundary, HALT/CLEAR and recovery tests.
5. Only after the strategy approvals and E0/E1/E2 acceptance gates pass, integrate STR-01 as a TradeIntent producer through E2 and E1.

## Safety and evidence rules

- E0 is a one-shot mechanical harness, not the STR-01 strategy and not a continuous two-day community bot.
- The STR-01 candidate module does not create a TradeIntent or call broker execution APIs.
- The E1/E2 compile probe is no-trade; successful compilation is not terminal runtime acceptance.
- DEMO and LIVE datasets are separate. LIVE observer capture is read-only; it does not establish fills or slippage.
- No LIVE execution, profitability claim, community distribution or 48-hour community experiment is approved.
- Preserve original CSV event/summary records. Do not infer a trade from a READY_UNARMED event.
- Keep account identifiers, IP addresses, local paths and device identifiers out of shared evidence. Redact them before external distribution.

## Repository map

- `docs/` — testing, execution, onboarding, and contract documentation.
- `src/` — versioned observer, E0 harness, E1/E2 core and STR-01 candidate source.
- `evidence/` — owner and tester submissions, immutable run records and build artifacts.
- `audit/` — reconciliation, validation and review findings.
- `releases/` — versioned release packages only after approval.

The repository and Notion are cross-referenced working records. If they conflict, stop and reconcile the specific source revision and evidence rather than silently choosing one.
