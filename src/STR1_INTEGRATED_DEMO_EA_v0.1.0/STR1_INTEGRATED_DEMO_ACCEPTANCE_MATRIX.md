# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Verified source head:** `4647d9dfd335fb3d000d4b12b547c1fe15d66d68`  
**PR:** [#18](https://github.com/Flux-web3/TickScalper/pull/18) — open, draft and unmerged.  
**Base:** `audit/docs-and-evidence-reconciliation-2026-11-20`.  
**Push CI:** [run 44782263053](https://github.com/Flux-web3/TickScalper/actions/runs/44782263053) — passed.  
**PR CI:** [run 44782276410](https://github.com/Flux-web3/TickScalper/actions/runs/44782276410) — passed.  
**MetaEditor / terminal build:** 5.0.0.6327.

## Build and source acceptance

| Gate | Evidence | Status |
|---|---|---|
| Runnable Expert Advisor | Integrated EA with event handlers, Tickmill-Demo identity checks, seven output streams and final reconciliation | **PASS — native compile and package verified** |
| Loss-aware collection | Pinned STR1 v0.4.2 CopyTicksRange collector, active-ms cursor reconciliation, priming, recovery, tick-flag checks, bounded queues and stream health | **PASS — dependency build; owner-terminal replay pending** |
| Broker/account restriction | Exact Tickmill-Demo company/server selection and DEMO account mode; LIVE rejected | **PASS — source gates and regression coverage** |
| Instrument restriction | Shared EURUSD/XAUUSD supported-prefix constants; exact full symbol and owner instrument-profile ID required when candidate evaluation is enabled | **PASS — source gates and regression coverage** |
| Data-only mode | Research evaluation false permits unbound expected symbol/profile and emits DATA_ONLY_UNBOUND identity | **PASS — source and input-validation coverage** |
| Candidate configuration | Uncalibrated feature horizon default is zero and fails candidate configuration validation; all approvals default false | **PASS — fail-closed source-policy coverage** |
| Candidate/live quote gating | Candidate requires a Bid/Ask OnTick observation after CAPTURE_ARMED, fresh collector age, clean collector integrity, reviewed tick flags, approved volatility/session, no exposure and elapsed cooldown | **PASS — source-policy coverage; terminal scheduling still pending** |
| Callback/collector age semantics | Feature snapshot callback age and candidate-context collector age are kept as distinct clocks | **PASS — regression test** |
| Session clock | Broker-server-time window is half-open [start,end), supports overnight windows, and requires explicit confirmed OS time synchronization because TimeTradeServer is calculated in the terminal | **PASS — source-policy coverage; owner clock and session profile not yet validated** |
| Local held-intent overlap | A locally prepared intent blocks another preparation until its short expiry; stale callback/collector age invalidates it; the same signal cannot silently renew after expiry | **PASS — source-policy coverage** |
| Intent evidence integrity | Event row and feature row must both be accepted before the EA marks/prints PREPARED_HELD; either failure invalidates the run | **PASS — regression assertion and native compile** |
| E3 bridge | Approved candidate maps to the versioned E1/E2 TradeIntent contract, preserving source quote/run, profile, parameter/model, cost and owner-risk references | **PASS — bridge probe compiles; owner-terminal probe pending** |
| Intent identity | Canonical 64-bit FNV-1a offset used for deterministic bridge ID; downstream E1 retains durable idempotency and duplicate rejection responsibility | **PASS — source regression and compile; not a cryptographic identifier** |
| Per-symbol chart lease | Temporary terminal global variable acquired atomically by compare-and-set; per-run token required for release; no check-then-act acquisition or unconditional delete | **PASS — source regression and compile; concurrent-chart terminal test pending** |
| Non-submission boundary | No E1 execution-adapter/E2 risk-governor route, no OrderSend/OrderCheck/CTrade/position mutation API; compile-time submission switch is false | **PASS — source-policy coverage** |
| CSV schema alignment | Seven header/row writer pairs reconciled after accounting for the 11-field identity prefix; queue rejects any row field-count mismatch | **PASS — events 34, raw 36, callbacks 21, features 50, polls 36, snapshot 16, summary 62 fields** |
| Dependency reconciliation | Seven copied STR1 v0.4.2 include files byte-identical; the three differences are intentionally scoped build identity, supported broker/instrument profile policy and E3 telemetry schema | **PASS — compared against canonical source** |
| Python source-policy regression | E1/E2 75; candidate 10; integrated E3 32 | **PASS — 117/117** |
| Native MetaEditor build | E0 harness, E1/E2 probe, candidate probe, E3 bridge probe and actual Integrated DEMO EA | **PASS — 5/5 targets, each 0 errors / 0 warnings** |
| Binary provenance | Every EX5 digest in compile-results matches its packaged binary | **PASS — 5/5** |
| Artifact manifest | Manifest source SHA and checked-out SHA equal the verified source head; every packaged manifest file independently matches byte count and SHA-256 | **PASS — 38/38 entries** |

## Final-head build artifact

**Push artifact:** [TickScalper-MetaEditor-build — artifact 14651878717](https://github.com/Flux-web3/TickScalper/actions/runs/44782263053/artifacts/14651878717)

| Item | SHA-256 / value |
|---|---|
| Source and checked-out commit | `4647d9dfd335fb3d000d4b12b547c1fe15d66d68` |
| CI run ID | `44782263053` |
| Outer GitHub ZIP | `BB268684EF5522F4C8293FB0AAF79CF740A34390775AC3B7A92B3099DFA4EF7E` |
| Inner `TickScalper_MT5_build.zip` | `0AF936E59C24DDC7AEF3779584403C5801EB5EDF6DA30D8F40C71F301704B370` |
| Integrated EA EX5 | `F939B77F842CEE07F24C0ACF94A50BAFEAFBDE11D6001783EA1DBA11E61C1C46` |

The five compiler-result EX5 hashes independently match the packaged E0, E1/E2, candidate, E3 bridge and integrated EA binaries. MetaEditor records exit code 1 for each one-file command, but the workflow verdict is explicitly based on the compiler log's complete `0 errors, 0 warnings` result plus deletion-before-build and presence/hash verification of the newly generated EX5. No compiler error or warning is being waived.

## Runtime and promotion gates

| Gate | Evidence required | Status |
|---|---|---|
| Integrated E3 EA owner-terminal run | Exact EA EX5 SHA, source SHA, full input snapshot, Experts log, all seven CSVs and no-order evidence | **NOT RUN** |
| Default data-only capture | Tickmill-Demo, research evaluation and all model/cost/session/regime/risk approvals false, expected symbol/profile unbound, no candidate/intent | **NOT RUN** |
| EURUSD and XAUUSD observer capture | Separate exact-symbol Tickmill-Demo runs with clean final summaries and complete evidence folders | **NOT RUN** |
| E3 synthetic bridge probe in owner MT5 | Execute synthetic BUY/SELL, approval, expiry, identity, idempotency and missing-live-quote assertions | **NOT RUN — compiled in CI only** |
| Live quote after arm | Terminal evidence that candidate generation waits for a qualifying post-CAPTURE_ARMED Bid/Ask callback and valid collector Bid/Ask features | **NOT RUN — source regression coverage only** |
| Concurrent chart lease | Two simultaneous same-symbol chart initializations; exactly one must own the lease, and release must not clear a successor | **NOT RUN — atomic source path compiled; terminal concurrency evidence pending** |
| Candidate synthetic probe | Owner MT5 component assertions | **PARTIAL PASS — submitted journal records 30/30; tested EX5/source commit is not cryptographically bound** |
| Candidate market replay | Chronological, exact-profile Tickmill-Demo EURUSD/XAUUSD replay | **NOT COMPLETE** |
| Held-intent runtime audit | Candidate, source quote, signal/intent ID, expiry, both telemetry rows and approvals reconcile | **NOT RUN** |
| E0 negative preflight | Wrong account/server/symbol, duplicate Run ID, stale state and full arm-blocker matrix | **PARTIAL — unarmed attachments and reused-Run-ID refusal observed** |
| E0 BUY/SELL order lifecycle | Supervised entry, acknowledgement/fill, initial server-side SL, close deal and final flat History reconciliation | **NOT RUN** |
| E1/E2 terminal runtime | Durable reservation ledger, restart/crash, concurrency, duplicate/ambiguous outcome, risk limits and HALT/CLEAR | **NOT RUN** |
| Strategy calibration | Frozen per-instrument parameter sets, executable-side cost/net-edge assessment and validated protective-exit model | **NOT APPROVED** |
| Submission-capable DEMO integration | Separate reviewed E2 reservation followed by E1 submission after every prerequisite gate | **NOT BUILT** |
| LIVE execution / community distribution | Independent release approval and complete broker/runtime evidence | **NOT APPROVED** |

## Promotion rule

This build is a read-only Tickmill-Demo observer and local held-intent evidence collector. It cannot submit broker orders. `CAPTURE_ARMED` means only that the recorder passed priming and collector checks; it is not a trade-enabled state. A clean compile, source-policy suite or compiled synthetic probe is not owner-terminal runtime acceptance, broker execution proof, market replay, profitability evidence or permission to trade.

The next safe milestone is owner-terminal **data-only** validation on Tickmill-Demo EURUSD and XAUUSD, followed by evidence reconciliation and exact-profile chronological replay. E0 BUY/SELL lifecycle and E1/E2 terminal-runtime gates remain separate prerequisites. No change in this PR authorises order submission, LIVE execution or community distribution.
