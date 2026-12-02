# STR-01 Integrated DEMO EA — E3 Acceptance Matrix v0.1.0

**Disposition:** PR [#18](https://github.com/Flux-web3/TickScalper/pull/18) is draft, open and unmerged. This candidate is Tickmill-Demo-only, read-only and has no broker-order submission route.

## Provenance rule

The build-specific source commit, CI run, compiler version, EX5 hashes, file hashes and byte counts are defined by the **manifest.json and compile-results.json inside the exact CI artifact being tested**. Those files are authoritative for each build. Do not copy EX5 hashes from an older run or assume binaries from different artifacts are interchangeable. Stop if the manifest, compile results and actual package bytes disagree.

The compiled EA to install is `IntegratedEA/STR1_IntegratedDemoObserver.ex5`. Use the matching `IntegratedEA/OWNER_TERMINAL_RUNBOOK.md` from the same artifact. The runbook and source-level acceptance matrix in the Git branch are useful references, but the selected artifact's manifest binds the actual package.

## Design and source acceptance

| Gate | Requirement | Status |
|---|---|---|
| Runnable EA | Integrated observer with event handlers, Tickmill-Demo identity checks, seven data streams and final reconciliation | **CI PASS — native compile** |
| Loss-aware collection | v0.4.2 CopyTicksRange collector, active-millisecond cursor, priming, recovery, tick-flag checks, bounded queues and stream health | **Source/compile PASS; owner replay pending** |
| Account and broker | Exact Tickmill-Demo company/server and DEMO account mode; reject LIVE and other brokers | **Source-policy PASS; owner terminal confirmation pending** |
| Instruments | EURUSD/XAUUSD supported prefixes; exact symbol and owner profile required in candidate mode | **Source-policy PASS** |
| Data-only mode | Research evaluation false; blank expected symbol/profile accepted and marked DATA_ONLY_UNBOUND | **Source-policy PASS** |
| Candidate gates | Fresh post-CAPTURE_ARMED Bid/Ask callback, distinct callback/collector ages, collector integrity, reviewed tick flags, approved session/regime, exposure and cooldown checks | **Source-policy PASS; terminal scheduling pending** |
| Held-intent bridge | Maps eligible candidate to existing E1/E2 TradeIntent contract; local PREPARED_HELD only | **Source/compile PASS; owner-terminal bridge probe pending** |
| Lease | Atomic per-symbol terminal lease, run token, safe release, fail closed if lease disappears | **Source-policy PASS; concurrent-terminal test pending** |
| Non-submission | No E1/E2 route, OrderSend, OrderCheck, CTrade or position mutation; compile-time submission switch false | **Source-policy PASS** |
| Telemetry schemas | Seven output streams; header/row widths and identity prefixes reconciled | **Source-policy PASS** |
| Source-policy suites | E1/E2 75; candidate 10; integrated E3 35 | **120/120 PASS** |
| Native MetaEditor | E0, E1/E2 probe, candidate probe, E3 bridge probe and actual Integrated EA | **5/5 targets; each 0 errors / 0 warnings (5.0.0.6368)** |
| Package provenance | Each EX5 matches compile-results; all manifest file bytes match | **38/38 manifest files and 5/5 EX5 digests verified** |

| Account allowlist runtime | Test one approved login, one unlisted login, blank input and typed/connected-login mismatch | **NOT RUN — source tests and compile only** |\n\n## Owner-terminal acceptance — outstanding

| Gate | Evidence required | Status |
|---|---|---|
| Account allowlist runtime | Test one approved login, one unlisted login, blank input and typed/connected-login mismatch | **NOT RUN — source tests and compile only** |
| Integrated EA install/data-only test | Exact EX5/source hashes, input snapshot, Experts log, seven CSVs and zero-order evidence | **NOT RUN** |
| EURUSD capture | Separate Tickmill-Demo run; exact Market Watch symbol; clean final summary; complete evidence | **NOT RUN** |
| XAUUSD capture | Separate Tickmill-Demo run; exact Market Watch symbol; clean final summary; complete evidence | **NOT RUN** |
| E3 synthetic bridge probe | Owner MT5 execution of the compiled BUY/SELL, approval, identity, expiry, idempotency and missing-live-quote cases | **NOT RUN — compile only** |
| Post-arm quote scheduling | Evidence that candidate evaluation waits for a qualifying callback after recorder arming | **NOT RUN** |
| Same-symbol lease concurrency | Two simultaneous same-symbol chart instances; exactly one lease owner; safe release | **NOT RUN** |
| Profile quality and replay | Per-symbol tick-flag/data-quality review and chronological Tickmill-Demo replay | **NOT COMPLETE** |
| Candidate synthetic probe | Previous owner run was 30/30 on the PR #15 EURUSD synthetic fixture, but that EX5 is not the candidate binary in this PR #18 artifact | **HISTORICAL PASS — do not transfer to this build** |
| E0 lifecycle | Full negative preflight and supervised DEMO BUY/SELL → initial server SL → close → flat History reconciliation | **NOT COMPLETE** |
| E1/E2 terminal runtime | Ledger, restart/crash, concurrency, idempotency, risk limits and HALT/CLEAR | **NOT RUN** |
| Strategy readiness | Frozen instrument parameters, executable-side costs/net edge and validated protective exits | **NOT APPROVED** |
| Submission-capable integration | Separate reviewed E2 reservation followed by E1 submission after all prerequisites | **NOT BUILT** |
| LIVE / community | Separate approval and complete broker/runtime evidence | **NOT APPROVED** |

## Immediate next milestone

Run the **default data-only** configuration separately on Tickmill-Demo EURUSD and XAUUSD, following the exact owner runbook bundled with the selected artifact:

1. Enter the actual connected MT5 login in `InpAuthorizedAccountNumber`; it must be on the approved allowlist.\n2. Set `InpEvaluateResearchSignals=false`.
3. Leave `InpExpectedInstrumentProfileId` and `InpExpectedSymbol` blank.
4. Keep all parameter, net-edge, protective-exit, tick-flag, session, volatility, risk and cost approvals false; leave the intent envelope at zero/default.
5. Confirm Tickmill-Demo account/server identity and use the exact Market Watch symbol on each chart.
6. Preserve one complete run folder per instrument, all seven CSV files, the complete Experts log, the saved input set, the exact artifact/source/EX5 hashes and a no-order/no-deal/no-position check.
7. Upload each run separately and wait for evidence review before enabling research-signal evaluation.

`CAPTURE_ARMED` / `ARMED` means the recorder is ready; it does not mean that trading is armed. Data-only mode must not create a candidate or intent. Do not manually clear lease variables; if a lease remains after an abnormal stop, use the terminal restart procedure in the owner runbook.

## Promotion rule

The integrated observer is a data and held-intent evidence build, **not a submission-capable EA**. A prepared intent is not an E2 risk approval or broker order. E0 lifecycle, E1/E2 terminal runtime, per-profile replay, cost/net-edge calibration and protective-exit validation remain separate gates. No setting in this build authorises order submission. LIVE execution and community distribution remain NOT APPROVED.
| Account allowlist | Typed MT5 login must match the connected MT5 login and one of seven owner-approved IDs; check occurs before lease/files | **Source tests PASS; compiled 0 errors / 0 warnings; owner account-pass/reject test pending** |
