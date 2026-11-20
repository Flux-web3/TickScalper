# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Source head:** `b9cc254f0ef66a6d7c6d6370a8f52d58efa7cccf`  
**PR:** [#18](https://github.com/Flux-web3/TickScalper/pull/18) — open, draft and unmerged.  
**Base:** `audit/docs-and-evidence-reconciliation-2026-11-20` (`e40d3cec343b351d2aa599b9e7ab2e38e845b8ac`).  
**CI:** push [44775898603](https://github.com/Flux-web3/TickScalper/actions/runs/44775898603) — passed; PR [44775908562](https://github.com/Flux-web3/TickScalper/actions/runs/44775908562) — passed.  
**MetaEditor / terminal build:** 5.0.0.6327.

## Build acceptance

| Gate | Evidence | Status |
|---|---|---|
| Runnable Expert Advisor | Integrated EA source, event handlers, Tickmill-Demo identity gates, seven output streams and final reconciliation | **PASS — source present and compiled** |
| Loss-aware collection | Pinned STR1 v0.4.2 quote cursor, CopyTicksRange reconciliation/recovery, warm-up, bounded buffers, queue health and telemetry | **PASS — required dependencies compiled; live replay pending** |
| Instrument/profile restrictions | Tickmill-Demo account/server only; EURUSD/XAUUSD prefix validation; exact full symbol required for research evaluation | **PASS — source gates and regression coverage; owner-terminal profile run pending** |
| Candidate gating | Exact broker/instrument/symbol/source identity, collector-committed quote age, post-`CAPTURE_ARMED` Bid/Ask OnTick event, session, tick-flag review, volatility, exposure and cooldown | **PASS — source-policy suite** |
| Pre-arm callback isolation | Warm-up/priming live-event and callback-age state reset at the arm transition; E3 bridge independently blocks a missing post-arm live quote | **PASS — regression assertions and synthetic bridge negative case** |
| Per-symbol instance lease | Terminal global variable is claimed with compare-and-set; check-then-act existence logic removed; collision fails closed | **PASS — regression assertion; live concurrent-chart test remains a runtime gate** |
| Held-intent bridge | Maps an approved candidate to the versioned E1/E2 TradeIntent contract; records provenance and local `PREPARED_HELD` state | **PASS — bridge and synthetic probe compiled; owner-terminal probe pending** |
| Broker order boundary | E1 adapter/E2 governor not routed into EA; no OrderSend/OrderCheck/CTrade/position-mutation API; compile-time submission switch false | **PASS — source-policy checks** |
| Python source-policy regression | E1/E2 75; candidate 10; integrated E3 27 | **PASS — 112/112** |
| Native MetaEditor build | E0 harness, E1/E2 probe, candidate probe, E3 bridge probe and actual integrated EA | **PASS — 5/5; each log reports 0 errors / 0 warnings and a fresh EX5 exists** |
| Binary provenance | All five generated EX5 files independently match compile-results SHA-256 entries | **PASS — 5/5** |
| Manifest integrity | Source SHA, checked-out SHA, run ID, tool versions, file sizes and hashes | **PASS — 38/38 entries independently verified** |
| CSV schema reconciliation | Seven integrated EA headers matched to their row writers after expanding the 11-field identity prefix; runtime queue also rejects field-count mismatch | **PASS — events 34, raw 36, callbacks 21, features 50, polls 36, snapshot 16, summary 62 fields** |
| Copied dependency reconciliation | Seven of ten copied STR1 v0.4.2 include files are byte-identical; three intentional differences are build identity, supported broker/instrument profile policy and E3 telemetry columns | **PASS — customisations identified and scoped** |

**Final-head CI artifact:** [TickScalper-MetaEditor-build — artifact 14649487125](https://github.com/Flux-web3/TickScalper/actions/runs/44775898603/artifacts/14649487125)  
**Outer GitHub artifact ZIP SHA-256:** `5F6624DCAB24355313A7B998C5BB74B6B44A8CAAB7C389D33A812FACD8EFAAE8`  
**Inner `TickScalper_MT5_build.zip` SHA-256:** `24B483EF153B708375EC10F3B8145017EF1AD6B544FC9A47C40B90500A982FF9`  
**Integrated EA EX5 SHA-256:** `30ED23404630A5FC7C0A06CE5C2F6BD261C5CF24D672AC33CBD03035BA78FB9C`  
**Manifest:** source and checked-out commit both equal `b9cc254f0ef66a6d7c6d6370a8f52d58efa7cccf`; CI run ID `44775898603`.

MetaEditor records exit code `1` for each one-file compile in this run. The build verdict is based on the compiler log's explicit `0 errors, 0 warnings` result plus deletion-before-build and presence/hash verification of each newly generated EX5; the recorded code is not treated as a Unix-style failure code.

## Runtime and promotion gates

| Gate | Evidence required | Status |
|---|---|---|
| Integrated E3 EA owner-terminal run | Exact EA EX5/source SHA, full inputs snapshot, Experts log, all seven CSVs and no-order evidence | **NOT RUN** |
| Default data-only run | Research evaluation and all model/cost/session/regime/risk approvals false; expected symbol/profile unbound; no candidate/intent | **NOT RUN** |
| EURUSD and XAUUSD observer capture | Separate exact-symbol Tickmill-Demo runs with full CSV sets and clean final summaries | **NOT RUN** |
| E3 synthetic bridge probe in owner MT5 | Execute synthetic BUY/SELL, idempotency, approval/envelope and missing-live-quote assertions | **NOT RUN — CI compile only** |
| Post-arm quote gate under terminal scheduling | Confirm no candidate before a qualifying Bid/Ask OnTick after `CAPTURE_ARMED` | **NOT RUN — code regression covered; terminal scheduling evidence pending** |
| Concurrent per-symbol lock | Two simultaneous chart initialisations; only one instance must acquire the lease | **NOT RUN — atomic source path and compile verified** |
| STR-01 candidate synthetic probe | Owner MT5 component assertions | **PASS — submitted log records 30/30; tested EX5/source commit are not cryptographically bound** |
| Candidate DEMO quote replay | Chronological replay of exact-profile Tickmill-Demo EURUSD/XAUUSD captures | **NOT COMPLETE** |
| Held-intent runtime audit | Source quote, signal ID, intent ID, sequence and approval references reconcile | **NOT RUN** |
| E0 negative preflight | Complete wrong-account/server/symbol, duplicate Run ID, stale-state and arm-blocker matrix | **PARTIAL — unarmed attachment and reused-Run-ID refusal observed** |
| E0 BUY/SELL lifecycle | Supervised entry, broker acknowledgement/fill, initial server-side SL, close deal and final flat History reconciliation | **NOT RUN** |
| E1/E2 terminal runtime | Risk policy, durable reservation ledger, restart/crash, concurrency, duplicate/ambiguous outcome, risk limits and HALT/CLEAR | **NOT RUN** |
| Strategy calibration | Frozen per-instrument parameter sets, executable-side costs/net edge and validated protective-exit model | **NOT APPROVED** |
| Submission-capable DEMO integration | Separate reviewed E2 reservation followed by E1 submission after prerequisite gates | **NOT BUILT** |
| LIVE execution / community distribution | Independent release approval and completed broker/runtime evidence | **NOT APPROVED** |

## Promotion rule

This build is a read-only observer and local held-intent evidence collector. It cannot submit broker orders. `CAPTURE_ARMED` means only that the recorder passed priming and collector checks; it is not a trading-enabled state. A clean compile, source-policy test or synthetic component probe is not broker runtime acceptance, market replay, profitability evidence or permission to trade.

The next safe milestone is owner-terminal **data-only** validation on Tickmill-Demo EURUSD and XAUUSD, followed by full evidence reconciliation and profile-specific chronological replay. The E0 order lifecycle and E1/E2 terminal-runtime gates remain separate prerequisites. No change in this PR authorises order submission, LIVE execution or community distribution.
