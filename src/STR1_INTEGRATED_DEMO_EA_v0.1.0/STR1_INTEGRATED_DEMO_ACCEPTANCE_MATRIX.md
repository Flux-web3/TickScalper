# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Scope:** runnable Tickmill-Demo read-only Expert Advisor, STR-01 candidate evaluation and local held-TradeIntent bridge.  
**PR:** [#18](https://github.com/Flux-web3/TickScalper/pull/18) — open, draft and unmerged.  
**Source head:** `a84a5ac119205482b09a8c16743adf68a20c4b08`.  
**CI:** push run [44774818776](https://github.com/Flux-web3/TickScalper/actions/runs/44774818776) passed; PR-context run is tracked separately before final acceptance.  
**MetaEditor:** 5.0.0.6327.

## Build acceptance

| Gate | Evidence | Status |
|---|---|---|
| Runnable Expert Advisor | Integrated EA source, event handlers, Tickmill-Demo identity gates, file streams and final reconciliation | **PASS — source present and compiled** |
| Existing loss-aware collection | Pinned STR1 v0.4.2 cursor, CopyTicksRange reconciliation/recovery, warm-up, bounded queues and stream handling | **PASS — reused dependencies compile; live replay pending** |
| Supported instruments | Exact Tickmill-Demo account/server; EURUSD/XAUUSD prefix validation; exact full symbol required for research evaluation | **PASS — source gate and regression coverage; terminal profile confirmation pending** |
| Candidate integration | Exact source/profile identity, collector-committed quote age, fresh post-`CAPTURE_ARMED` Bid/Ask OnTick requirement, session, volatility, tick flags, exposure and cooldown | **PASS — 26/26 E3 source-policy tests** |
| Held-intent mapping | Existing E1/E2 TradeIntent contract, parameter/net-edge/protective-exit, cost-model and owner-risk references; bounded local intent envelope | **PASS — E3 bridge compiled; synthetic bridge probe not yet run in owner terminal** |
| Post-arm callback boundary | Warm-up callbacks and callback-age state are cleared at arm transition; bridge independently rejects missing live quote | **PASS — explicit source regression assertion** |
| Non-submission boundary | No E1 adapter/E2 governor route from EA; no broker order or position mutation API; compile-time submission constant false | **PASS — source-policy suite and compile-time guard** |
| Python source-policy suites | E1/E2, candidate and integrated E3 suites | **PASS — 111/111 (75 + 10 + 26)** |
| Native MetaEditor compile | E0 harness, E1/E2 probe, candidate probe, E3 bridge probe and actual Integrated DEMO EA | **PASS — 5/5 targets; each 0 errors / 0 warnings** |
| Manifest integrity | SHA-256 and byte-count verification for packaged files; source and checked-out commit identity | **PASS — 38/38 entries verified** |

**Final-head build artifact:** [TickScalper-MetaEditor-build, artifact 14649026692](https://github.com/Flux-web3/TickScalper/actions/runs/44774818776/artifacts/14649026692). Archive SHA-256: `09E4C3980EC72934389D724AF2B04E3CBB57AB402719A25AC7D0AA3ED3AF35BD`.

**Integrated EA binary:** `IntegratedEA/STR1_IntegratedDemoObserver.ex5` — SHA-256 `8EAAF2B0AAEEB7010ACDD8900A5412A79BA2B0AE84779FD6D67E896D33554CDC`. The manifest source and checked-out commit both equal the source head above.

## Runtime and promotion gates

| Gate | Evidence required | Status |
|---|---|---|
| E3 EA owner-terminal compile/run | Exact EA EX5 SHA, source SHA, Experts log, inputs and no-order evidence | **NOT RUN** |
| Default fail-closed E3 run | Data-only configuration; research/model/cost/session/regime/risk inputs false; no candidate/intent | **NOT RUN** |
| EURUSD and XAUUSD E3 observer capture | Separate exact-symbol Tickmill-Demo runs with complete CSVs, Experts logs and integrity summaries | **NOT RUN** |
| E3 synthetic bridge probe in owner MT5 | Execute the new synthetic BUY/SELL, approval, envelope, idempotency and missing-live-quote bridge assertions | **NOT RUN — compiled in CI only** |
| STR-01 candidate synthetic probe | Candidate component assertions in owner MT5 | **PASS — owner log records 30/30; owner EX5/source provenance is not cryptographically bound** |
| Candidate DEMO quote replay | Chronological replay of exact-profile Tickmill DEMO quotes, with separate EURUSD/XAUUSD identities | **NOT COMPLETE** |
| Held-intent runtime audit | Source quote, signal ID, intent ID, source sequence and approval references reconcile | **NOT RUN** |
| E0 negative preflight | Full wrong-account, wrong-server, wrong-symbol, duplicate Run ID, stale-state and arm-blocker matrix | **PARTIAL — unarmed EURUSD/XAUUSD attachment and reused-Run-ID refusal observed** |
| E0 BUY/SELL lifecycle | Supervised entry, server-side initial SL, broker acknowledgement/fill, close deal and final flat History reconciliation | **NOT RUN** |
| E1/E2 terminal runtime | Account risk policy, durable reservation ledger, restart/crash, contention, duplicate, ambiguous outcome, risk limits and HALT/CLEAR | **NOT RUN** |
| Strategy calibration | Frozen per-instrument parameter sets, executable-side costs/net edge and validated protective-exit policy | **NOT APPROVED** |
| Submission-capable DEMO integration | Separate reviewed E2 reservation followed by E1 submission after all prerequisite gates pass | **NOT BUILT** |
| LIVE execution / community distribution | Independent release approval and completed broker/runtime evidence | **NOT APPROVED** |

## Promotion rule

This build is a read-only observer and local held-intent evidence collector. It does not submit orders. `CAPTURE_ARMED` means only that the recorder passed priming/collector checks; it is not a trading-enabled state. A clean compile or synthetic component test is not broker runtime acceptance, market replay, profitability evidence or permission to trade.

The next safe milestone is owner-terminal data-only validation on Tickmill-Demo EURUSD and XAUUSD, followed by evidence reconciliation and profile-specific chronological replay. E0 order-lifecycle and E1/E2 terminal-runtime gates remain separate prerequisites. No change in this PR authorises submission, LIVE execution or community distribution.
