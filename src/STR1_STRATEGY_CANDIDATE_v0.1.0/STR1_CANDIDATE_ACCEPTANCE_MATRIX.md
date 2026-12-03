# STR-01 Candidate v0.1.0 — Acceptance Matrix

**Candidate PR:** [#15](https://github.com/Flux-web3/TickScalper/pull/15) — open, draft, unmerged.  
**CI PR head:** `d4176acf218d95c0549cdea80773ac400af3e6e8`.  
**Manifest source commit:** `6f8263e333c6b5c658b6afe08287dd677c7f6b55` (PR merge-context tree).  
**CI run:** [44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406), 20 November 2026.  
**Artifact:** [14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438).

| Gate | Required evidence | Current state |
|---|---|---|
| Candidate source added | Versioned module on isolated branch | **PASS** — PR #15 |
| Candidate source-policy | Forbidden execution APIs absent; configuration and approval boundaries checked | **PASS** — 9/9 |
| Existing E1/E2 source-policy | Regression suite remains green | **PASS** — 75/75 |
| Native MetaEditor compile | E0, E1/E2 and candidate synthetic probe compile | **PASS** — MetaEditor 5.0.0.6327; 0 errors / 0 warnings on all three targets |
| Build manifest | Hash and byte-count validation | **PASS** — 15/15 |
| Candidate probe inside owner MT5 | Synthetic assertions execute; Experts output proves all pass | **PASS** — owner log records 30/30 passed, 0 failed; binary provenance not yet bound |
| Config validation | Missing, non-finite, zero and out-of-range values fail closed | **PASS** — covered by owner-terminal synthetic probe 30/30 |
| BUY / SELL / FLAT | Deterministic direction and threshold behavior | **PASS** — covered by owner-terminal synthetic probe 30/30 |
| Feed and quote integrity | Connection, synchronization, collector, age and tick-flag review | Implemented as explicit gates; per-profile evidence review pending |
| Instrument separation | Exact broker profile, instrument profile and symbol | Implemented; calibrated per-instrument settings pending |
| Session / volatility | Explicit eligibility inputs and RMS variation bounds | Implemented as gates; calibration pending |
| Duplicate / cooldown | Existing exposure, pending intent and cooldown block new candidates | **PASS** — synthetic context gates exercised; live portfolio-state replay pending |
| Signal identity | Stable ID bound to strategy, parameter set, source run, quote sequence and direction | Implemented; collision/property testing pending |
| Net-edge model | Executable-side outcome estimate less commission, slippage and other costs | Not implemented / not approved |
| Protective stop and exits | Stop, invalidation, decay and maximum-hold policy | Not implemented / not approved |
| E2 risk approval | Account identity, risk, margin, exposure, daily loss and kill switch | Separate source exists; terminal runtime pending |
| E1 execution | Request validation, submission, unknown outcome, protection, reconciliation and close | Separate source exists; terminal runtime pending |
| E0 order lifecycle | Paired supervised DEMO BUY and SELL round trips | **NOT TESTED** by the 20 November unarmed submission |
| Community experiment | Integrated DEMO EA, owner runtime verification and controlled 48-hour pilot | **NOT APPROVED** |

**Owner-terminal evidence:** the 20 November runtime-smoke-test submission records 30/30 candidate assertions passing in MT5. The exact owner-run EX5 hash/source commit was not included, so binary provenance remains unverified. E0 BUY/SELL lifecycle and E1/E2 runtime remain outstanding.

## Promotion rule

A directional candidate is not an executable trade. No TradeIntent may be generated until parameter, net-edge, protective-exit, DEMO-profile, cost-model and owner risk-input approvals are explicit. The current E3 bridge prepares intents locally and cannot submit them. A TradeIntent still requires an independent E2 ALLOW decision and E1 execution validation.

A community pilot may be labelled experimental only after a separately approved integrated DEMO EA exists. It must not bypass protective stops, account-level risk controls, idempotency, reconciliation, emergency halt or owner-side broker-runtime validation.
