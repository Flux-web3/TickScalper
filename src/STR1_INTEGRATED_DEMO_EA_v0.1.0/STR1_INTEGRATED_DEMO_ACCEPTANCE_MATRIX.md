# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Scope:** runnable read-only Expert Advisor, candidate-to-TradeIntent bridge, native compile and runtime readiness.  
**PR:** #18 — draft and unmerged.

## Build acceptance

| Gate | Evidence required | Status |
|---|---|---|
| Runnable Expert Advisor | STR1_IntegratedDemoObserver.mq5 with OnInit/OnTick/OnTimer/OnDeinit, profile-bound inputs and evidence logging | Source added; native compile pending |
| Existing loss-aware collection | Reused CopyTicksRange, cursor reconciliation, warm-up, bounded queues, collector health and recovery | Source reused; runtime replay pending |
| Supported instruments | Tickmill-Demo EURUSD/XAUUSD data-only observer; exact symbol/profile binding mandatory when research evaluation is enabled | Source gate added; terminal profile confirmation pending |
| Candidate integration | Exact profile/source identity, age of last collector-committed quote, live OnTick after priming, collector/tick flags, current owner-approved server-time session window, volatility bounds, position/pending and cooldown checks | Source added; test/compile pending |
| Held intent integration | Existing E1/E2 contract; cost, owner risk, parameter, net edge and protective-exit approvals | Source added; test/compile pending |
| Submission boundary | No E1/E2 adapter/governor include or broker order/position mutation API; compile-time submit constant false | Source policy tests pending |
| Python suites | E1/E2, candidate and E3 source-policy tests | Rerun after EA addition |
| Native MetaEditor compile | E0, E1/E2, candidate, E3 script and actual E3 EA at 0 errors / 0 warnings | Rerun after EA addition |
| Manifest integrity | Source head + checkout SHA and per-file digest/bytes | Rerun after EA addition |

## Runtime and promotion gates

| Gate | Evidence required | Status |
|---|---|---|
| E3 EA owner-terminal compile/run | Exact EA EX5 SHA, branch head SHA, Experts log, profile inputs and no-order evidence | NOT RUN |
| Default fail-closed run | Unapproved research, model, cost, session/regime and risk inputs leave candidate/intent blocked | NOT RUN |
| EURUSD and XAUUSD observer | Separate exact-symbol Tickmill-Demo runs; clean collector/flag review and evidence integrity | NOT RUN |
| Candidate replay | Independently captured exact-profile Tickmill Demo quotes; chronological deterministic outputs | NOT COMPLETE |
| Held-intent audit | Candidate signal ID, intent ID, source sequence, parameter/model/risk/cost refs | NOT RUN |
| E0 negative preflight | Full wrong-account, symbol, reused run, stale-state and other arm blockers | PARTIAL — reused Run ID refusal observed |
| E0 BUY/SELL lifecycle | Order/fill, initial server SL, order/deal/position identity, close and final flat History | NOT RUN |
| E1/E2 terminal runtime | Risk policy, ledger, restart/crash, same-host contention, duplicate, ambiguous outcome, HALT/CLEAR | NOT RUN |
| Strategy calibration | Frozen per-instrument thresholds, net edge after costs and validated protective exits | NOT APPROVED |
| Submission-capable DEMO EA | Separate reviewed E2 reservation + E1 execution build after all prerequisite gates | NOT BUILT |
| LIVE / community distribution | Independent release approval and completed evidence package | NOT APPROVED |

## Promotion rule

The present EA is an observer and held-intent evidence collector. It must never submit orders. A clean compile is not a runtime, replay or trading pass. The next step after successful owner-terminal observer validation is data replay and strategy/model approval—not enabling order routing.
