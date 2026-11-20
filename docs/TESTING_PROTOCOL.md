# TickScalper testing protocol

**Status date:** 20 November 2026. This protocol separates observer data collection, mechanical order testing, strategy evaluation and integrated DEMO acceptance. A test in one track cannot close a gate in another.

## Current status

| Track | Verified | Still open |
|---|---|---|
| v0.4.2 read-only observer | 17 Nov: three MetaEditor compiles at 0/0; native synthetic suite 170/0; LIVE EURUSD capture and 3,496/3,496 raw/export row match | 69 BID + 1 ASK `FLAG_WITHOUT_CHANGE` observations require profile-specific review; separate smoke/longer capture and complete EX5 provenance remain outstanding; tester release not approved |
| E0 Tickmill DEMO harness | 20 Nov owner run: EURUSD and XAUUSD attach to Tickmill-Demo; both `READY_UNARMED`, `NOT_ARMED_NO_TRADE`, no order/deal/position tickets | Exact EX5/source provenance for attached binaries; negative preflight matrix; paired BUY/SELL order/close lifecycle and History reconciliation |
| E1/E2 shared execution/risk | PR #15 CI: 75/75 source-policy; no-trade compile probe builds 0/0 | Actual MT5 probe, FILE_COMMON ledger replay, corruption, restart, crash recovery, same-host contention, risk boundaries, HALT/CLEAR, emergency close |
| STR-01 candidate | PR #15 CI: 9/9 source-policy; synthetic probe compiles 0/0 | Owner-terminal synthetic probe; DEMO market replay by instrument; tick-flag review; parameter calibration; net-edge/cost model; protective stop/exits; out-of-sample evidence |
| Integrated continuous DEMO EA | Not implemented | STR-01 TradeIntent integration, E2/E1 wiring, end-to-end runtime, restart/reconciliation, owner acceptance |
| Community 48-hour test / LIVE | Not approved | Separate integrated release, risk policy, tester runbook, owner approval; LIVE requires further broker/entity/permission/strategy gates |

## PR and build provenance

The execution chain remains open/unmerged: [PR #10](https://github.com/Flux-web3/TickScalper/pull/10) → [#13](https://github.com/Flux-web3/TickScalper/pull/13) → [#14](https://github.com/Flux-web3/TickScalper/pull/14) → [#15](https://github.com/Flux-web3/TickScalper/pull/15). This chain is based on the v0.4.2 branch from PR #8; PR #9 is a separate historical-coverage probe.

Current PR #15 head: `d4176acf218d95c0549cdea80773ac400af3e6e8`. [CI run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406) succeeded with MetaEditor 5.0.0.6327. The E0 harness, E1/E2 no-trade probe and STR-01 candidate synthetic probe each compiled with 0 errors / 0 warnings. The E1/E2 source-policy suite passed 75/75; the candidate source-policy suite passed 9/9. [Artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438) has 15 manifest entries; all hashes and byte counts were independently verified.

Compile success is not native terminal execution. The current candidate probe and E1/E2 probe have not yet been executed in the owner's MT5 terminal. The E0 owner attachment is a completed unarmed preflight only, not an order lifecycle test.

## Test sequence

### A. Candidate synthetic probe — next owner action

1. Download artifact 14597014438 and extract only `Candidate/STR1_StrategyCandidate_CompileProbe.ex5`.
2. Copy it into the owner's MT5 `MQL5/Scripts` directory; refresh Navigator.
3. Run it on a chart with no trade permission required. It uses synthetic fixtures and contains no broker order API.
4. Save the complete Experts output. Require `failed=0` and `STR-01 CANDIDATE TESTS: ALL PASSED`; investigate any failed assertion before data replay.

### B. STR-01 market-data replay and calibration

1. Capture Tickmill DEMO EURUSD and XAUUSD separately with exact company/server/account-mode/symbol/profile identity.
2. Preserve original flags, Bid/Ask, timestamps and source sequence. Never normalize a tick anomaly silently.
3. Review data completeness and flag/value consistency for each exact instrument/profile. The 17 Nov LIVE EURUSD observations must not be generalized to DEMO or XAUUSD.
4. Replay the candidate deterministically; report directional-candidate and rejection counts by session/regime.
5. Freeze versioned parameters only after chronological training/validation/untouched holdout analysis. Include parameter-neighbourhood sensitivity and multiple-testing controls.
6. Complete executable-side costs (spread, commission, slippage, fees, swap where applicable), expected net edge, stop, invalidation/decay exit and max-hold policy before any TradeIntent integration.

### C. E0 mechanical DEMO lifecycle

The owner-only 20 Nov identity preflight is complete. Review the exact attached EX5/source provenance, then execute negative identity/permission/risk/volume/margin/stop/cost tests. Only after separate symbol profiles and risk inputs are reviewed and owner-approved should supervised paired DEMO BUY and SELL cycles run on separate symbols/Run IDs/Magic Numbers. Reconcile order, entry deal, stable position ID, initial server SL, exit deal, fees, realised P&L, position history and flat state. Do not blindly retry unknown outcomes.

### D. E1/E2 runtime

Run the no-trade compile probe in the actual Tickmill-Demo terminal. Then test ledger creation/replay/corruption, restart/crash recovery, two-chart and two-terminal same-host contention, intent duplication, account/symbol risk, minimum-volume feasibility, stale quotes, pending/unprotected positions, HALT/CLEAR, emergency close and manual reconciliation.

### E. Integrated DEMO release

Only after strategy, E0 and E1/E2 gates pass should the candidate be integrated as a TradeIntent producer. E2 independently admits or denies; E1 owns broker requests, fill reconciliation, position protection and close. The resulting continuous DEMO EA needs its own source/build/hash, terminal QA, emergency controls, owner acceptance and tester guide before a community pilot is considered.

## Interpretation and safety

- E0 is a one-shot mechanical harness, not the alpha strategy.
- STR-01 candidate output is not a probability, expected return or order request.
- E1/E2 source-policy tests are not native runtime tests.
- The DEMO terminal preflight does not prove any order was submitted.
- No P&L, win rate, profitability or live execution quality is established by current evidence.
- Keep current test execution on Tickmill DEMO. LIVE execution and community distribution remain not approved.
- Follow [the evidence upload workflow](GITHUB_WORKFLOW.md) and redact account/login IDs, IPs and local paths before committing.
