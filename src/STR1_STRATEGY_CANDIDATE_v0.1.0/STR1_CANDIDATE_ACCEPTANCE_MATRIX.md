# STR-01 Candidate v0.1.0 — Acceptance Matrix

| Gate | Required evidence | Current state |
|---|---|---|
| Candidate source added | Versioned module on isolated branch | Implemented; compile pending |
| Config validation | Missing, non-finite, zero and out-of-range values fail closed | Synthetic probe authored; runtime pending |
| BUY / SELL / FLAT | Deterministic symmetric direction rules | Synthetic probe authored; runtime pending |
| Feed and quote integrity | Connection, synchronization, collector, age, flag review | Implemented as explicit input gates; profile review pending |
| Instrument separation | Exact broker profile, instrument profile and symbol | Implemented; per-instrument settings pending |
| Session / volatility | Explicit eligibility inputs and RMS range | Implemented as explicit gates; calibration pending |
| Duplicate / cooldown | Existing exposure and cooldown must be clear | Implemented as explicit context gates |
| Signal identity | Stable ID bound to strategy, parameter set, source quote and direction | Implemented; collision/property testing pending |
| Net-edge model | Executable-side outcome estimate minus commission, slippage and other costs | Not implemented / not approved |
| Protective stop and exits | Stop, invalidation, decay and maximum holding policy | Not implemented / not approved |
| E2 risk approval | Account identity, risk, margin, exposure, daily-loss and kill switch | Separate E1/E2 source exists; terminal runtime pending |
| E1 execution | Exactly-once/unknown outcome, attached stop, reconciliation, close | Separate source exists; runtime pending |
| E0 order lifecycle | Paired supervised DEMO BUY and SELL round trips | Not tested by 20 November unarmed submission |
| Community experiment | Integrated DEMO EA, owner runtime verification, controlled 48-hour pilot | Not approved |

## Promotion rule

A directional candidate is not an executable trade. No TradeIntent may be generated until parameter, net-edge and protective-exit approvals are explicit. A TradeIntent still requires an independent E2 ALLOW decision and E1 execution validation.

A community pilot may be explicitly labelled experimental, but it must not bypass protective stops, account-level risk controls, idempotency, reconciliation, emergency halt or owner-side broker-runtime validation.
