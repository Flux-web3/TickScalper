# STR-01 candidate MT5 runtime probe review — 20 November 2026

## Scope

Reviewed the two owner-submitted files in:

- evidence/project-owner/runtime-smoke-test/new submission/20261120.log
- evidence/project-owner/runtime-smoke-test/new submission/20261120 (2).log

This review uses the committed, redacted copies. It does not reproduce account identifiers, public IPs or local terminal paths.

## Findings

### E0 unarmed attachment

The journal shows the terminal logged into Tickmill-Demo before the E0 harness attachment events. Separate EURUSD and XAUUSD instances logged READY_UNARMED with InpArmExecution=false. These records support unarmed identity/attachment acceptance only.

Later reattachment attempts on both charts were refused because the submitted Run IDs had already been used. This is consistent with the harness's single-use Run ID guard and is a safety-positive negative result. It is not a fresh preflight run.

### STR-01 candidate synthetic probe

The owner terminal loaded STR1_StrategyCandidate_CompileProbe. The Experts output records 30 passed assertions and zero failures, followed by:

- STR-01 CANDIDATE TEST RESULT: passed=30 failed=0
- STR-01 CANDIDATE TESTS: ALL PASSED

Coverage includes BUY, SELL, FLAT, stale quote, collector-integrity fault, unreviewed tick flags, unsynchronised symbol, exact-symbol mismatch, session and volatility gates, position/pending-intent, cooldown, spread, inter-tick gap, feature horizon, realised variation, stable signal identity, parameter/model approval and invalid configuration.

**Candidate synthetic probe: PASS — 30/30 in the owner terminal.**

### Evidence boundaries

The submitted journal does not demonstrate an E0 BUY/SELL order request; broker acknowledgement, fill or initial server-side protective stop; position/deal/order reconciliation; close request, closing deal or final flat-history reconciliation; an E1/E2 risk reservation, restart/crash recovery or cross-chart contention test; market-data replay; or parameter, expected-net-edge, cost and protective-exit calibration.

The exact EX5 binary hash and source commit used for the owner-terminal candidate probe are not present. The 30/30 result is accepted as an observed owner-terminal synthetic test result, but is not cryptographically bound to CI artifact 14597014438 or the later PR #17 rebuild.

The second journal includes a Tickmill-Live session earlier in the terminal history and a subsequent Tickmill-Demo login. E0 attachment evidence occurs after the Demo login. Do not describe the entire journal as Demo-only.

## Updated gate disposition

| Gate | Result |
|---|---|
| E0 unarmed EURUSD/XAUUSD attachment | PASS — no order sent |
| E0 duplicate Run ID negative case | PASS — reattachment refused |
| STR-01 candidate owner-terminal synthetic probe | PASS — 30/30 |
| Candidate owner EX5/source provenance | NOT VERIFIED |
| E0 negative-preflight matrix | NOT COMPLETE |
| E0 paired BUY/SELL and close/History lifecycle | NOT RUN |
| E1/E2 owner-terminal runtime | NOT RUN |
| Tickmill DEMO quote replay and profile review | NOT COMPLETE |
| Strategy parameter/net-edge/exit calibration | NOT COMPLETE |
| LIVE or community distribution | NOT APPROVED |

## Consequence for next build

The candidate's in-terminal synthetic probe gate is complete. The next safe source increment is the E3 candidate-to-TradeIntent contract bridge. It must remain non-submitting until E0 order lifecycle, E1/E2 runtime, DEMO feed replay and strategy calibration have passed. This review does not waive or reorder those prerequisites.
