# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Latest runtime-source correction:** `95d4f9caed07d844b743aa7feaa9b35e8835c6eb`  
**Latest verified build/package provenance commit:** `78d5ab47a139333aa0c8c7fba849cd1d23835153`  
**PR:** [#18](https://github.com/Flux-web3/TickScalper/pull/18) — open, draft and unmerged.  
**Base:** `audit/docs-and-evidence-reconciliation-2026-11-20` (`e40d3cec343b351d2aa599b9e7ab2e38e845b8ac`).  
**Final-head CI:** push [44826219298](https://github.com/Flux-web3/TickScalper/actions/runs/44826219298) and PR [44826228647](https://github.com/Flux-web3/TickScalper/actions/runs/44826228647), both passed.  
**MetaEditor / terminal build:** 5.0.0.6327.

The runtime-source correction after the earlier integration commit hardens vanished-lease handling; subsequent changes reconcile regression coverage and operator documentation. The package manifest records the exact checked-out commit.

## Build and source acceptance

| Gate | Evidence | Status |
|---|---|---|
| Runnable Expert Advisor | Integrated EA with event handlers, Tickmill-Demo identity checks, seven output streams and final reconciliation | **PASS — native compile and package verified** |
| Loss-aware collection | Pinned STR1 v0.4.2 CopyTicksRange collector, active-millisecond cursor reconciliation, priming, recovery, tick-flag checks, bounded queues and stream health | **PASS — dependency build; owner-terminal replay pending** |
| Broker/account restriction | Exact Tickmill-Demo company/server selection and DEMO account mode; LIVE rejected | **PASS — source gates and regression coverage** |
| Instrument restriction | Shared EURUSD/XAUUSD supported-prefix constants; exact full symbol and owner instrument-profile ID required when candidate evaluation is enabled | **PASS — source gates and regression coverage** |
| Data-only mode | Research evaluation false permits unbound expected symbol/profile and emits DATA_ONLY_UNBOUND identity | **PASS — source and input-validation coverage** |
| Candidate/live quote gating | Candidate requires a Bid/Ask OnTick observation after CAPTURE_ARMED, fresh collector age, clean collector integrity, reviewed tick flags, approved volatility/session, no exposure and elapsed cooldown | **PASS — source-policy coverage; terminal scheduling still pending** |
| Callback/collector age semantics | Feature snapshot callback age and candidate-context collector age are kept as distinct clocks | **PASS — regression test** |
| Session clock | Broker-server-time window is half-open [start,end), supports overnight windows and requires confirmed OS time synchronisation because TimeTradeServer is terminal-calculated | **PASS — source-policy coverage; owner clock/session profile not yet validated** |
| Local held-intent overlap | A locally prepared intent blocks another preparation until its short expiry; stale callback/collector age invalidates it; the same signal cannot silently renew after expiry | **PASS — source-policy coverage** |
| Intent evidence integrity | Event row and feature row must both be accepted before the EA marks/prints PREPARED_HELD; either failure invalidates the run | **PASS — regression assertion and native compile** |
| E3 bridge | Approved candidate maps to the versioned E1/E2 TradeIntent contract, preserving source quote/run, profile, parameter/model, cost and owner-risk references | **PASS — bridge probe compiles; owner-terminal probe pending** |
| Intent identity | Canonical 64-bit FNV-1a offset used for deterministic bridge ID; downstream E1 retains durable idempotency and duplicate rejection responsibility | **PASS — source regression and compile; not a cryptographic identifier** |
| Per-symbol chart lease | Temporary terminal global variable acquired atomically by compare-and-set; per-run token required for release; no check-then-act acquisition or unconditional delete | **PASS — source regression and compile; concurrent-chart terminal test pending** |
| Vanished lease during acquisition | Missing lease between temp-variable creation and compare-and-set fails initialisation; no automatic recreation/reacquisition that could admit a second chart | **PASS — explicit regression test; external/manual deletion remains prohibited** |
| Non-submission boundary | No E1 execution-adapter/E2 risk-governor route, no OrderSend/OrderCheck/CTrade/position mutation API; compile-time submission switch is false | **PASS — source-policy coverage** |
| CSV schema alignment | Seven header/row writer pairs reconciled after accounting for the 11-field identity prefix; queue rejects any row field-count mismatch | **PASS — events 34, raw 36, callbacks 21, features 50, polls 36, snapshot 16, summary 62 fields** |
| Dependency reconciliation | Seven copied STR1 v0.4.2 include files byte-identical; the three differences are intentionally scoped build identity, supported broker/instrument profile policy and E3 telemetry schema | **PASS — compared against canonical source** |
| Python source-policy regression | E1/E2 75; candidate 10; integrated E3 33 | **PASS — 118/118** |
| Native MetaEditor build | E0 harness, E1/E2 probe, candidate probe, E3 bridge probe and actual Integrated DEMO EA | **PASS — 5/5 targets, each 0 errors / 0 warnings** |
| Binary provenance | Every EX5 digest in compile-results matches its packaged binary | **PASS — 5/5** |
| Artifact manifest | Manifest source SHA and checked-out SHA equal the package provenance commit; every packaged manifest file independently matches byte count and SHA-256 | **PASS — 38/38 entries** |

## Current PR-head build artifact

**Final-head push artifact:** [TickScalper-MetaEditor-build — artifact 14673279219](https://github.com/Flux-web3/TickScalper/actions/runs/44826219298/artifacts/14673279219)

| Item | SHA-256 / value |
|---|---|
| Runtime implementation commit | `4647d9dfd335fb3d000d4b12b547c1fe15d66d68` |
| Package source and checked-out commit | `78d5ab47a139333aa0c8c7fba849cd1d23835153` |
| CI run ID | `44826219298` |
| Outer GitHub ZIP | `502BCE672CC77D00D55DA43BB8F9AE3287510EF29F4B0579C415E3BE2F8D979D` |
| Inner `TickScalper_MT5_build.zip` | `009C2567584161DAAFCDFAD0775CD4BB512AA894C7C7F45D5840395CD45E8137` |
| Integrated EA EX5 | `241D5E6D72753732982CCF77671709DCFE982445645563E82576963A1E65D3B7` |
| Manifest entries | 38/38 SHA-256 and byte-count matches |

**Compiler-result binary hashes:**

| Target | Errors | Warnings | EX5 SHA-256 |
|---|---:|---:|---|
| E0 execution harness | 0 | 0 | `482C6F8D979813094B001E407F6EF0A4D2B3345F95A6F3606EA629D9C121E81E` |
| E1/E2 execution-core probe | 0 | 0 | `83C5BA26D628B18F21B490D8FFED035237B02D1D98D4B59400734937AF2CFA63` |
| STR-01 candidate probe | 0 | 0 | `001DE80CC401579F6B988D370EA547F7BB53698139BC6E4274207AE6EF48C1C1` |
| E3 bridge probe | 0 | 0 | `97BFBA242BD585934D0140FEADC66056CBAD565FDBC2C960D19B8D8CABF3E0AB` |
| Integrated DEMO EA | 0 | 0 | `241D5E6D72753732982CCF77671709DCFE982445645563E82576963A1E65D3B7` |

All five EX5 file bytes were hashed independently and match these compiler-result values. MetaEditor records process exit code 1 for each one-file compile, but the workflow verdict is explicitly based on each complete compiler log's `0 errors, 0 warnings` result plus deletion-before-build and presence/hash verification of the newly generated EX5. No compiler error or warning is being waived.

## Runtime and promotion gates

| Gate | Evidence required | Status |
|---|---|---|
| Integrated E3 EA owner-terminal run | Exact EA EX5 SHA, source SHA, full input snapshot, Experts log, all seven CSVs and no-order evidence | **NOT RUN** |
| Default data-only capture | Tickmill-Demo, research evaluation and all model/cost/session/regime/risk approvals false, expected symbol/profile unbound, no candidate/intent | **NOT RUN** |
| EURUSD and XAUUSD observer capture | Separate exact-symbol Tickmill-Demo runs with clean final summaries and complete evidence folders | **NOT RUN** |
| E3 synthetic bridge probe in owner MT5 | Execute synthetic BUY/SELL, approval, expiry, identity, idempotency and missing-live-quote assertions | **NOT RUN — compiled in CI only** |
| Live quote after arm | Terminal evidence that candidate generation waits for a qualifying post-CAPTURE_ARMED Bid/Ask callback and valid collector Bid/Ask features | **NOT RUN — source regression coverage only** |
| Concurrent chart lease | Two simultaneous same-symbol chart initialisations; exactly one must own the lease, and release must not clear a successor | **NOT RUN — atomic source path compiled; terminal concurrency evidence pending** |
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
