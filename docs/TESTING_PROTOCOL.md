# TickScalper — Current Testing and Release Protocol

**Status date:** 22 November 2026  
**Current owner stage:** PR #18 — STR-01 Integrated DEMO Observer v0.1.0  
**Broker/account:** Tickmill MT5 DEMO only  
**Instruments:** EURUSD and XAUUSD, each with its exact Market Watch symbol  
**Mode for the next owner run:** data-only; no candidate, intent or broker order

## 1. Current build boundary

PR #18 is draft, open and unmerged. The integrated EA reuses the v0.4.2 loss-aware collector and adds fail-closed STR-01 candidate checks plus an E3 mapping to the existing E1/E2 TradeIntent contract. It is still a **read-only observer**:

- No E1 execution adapter or E2 account risk governor is invoked.
- No OrderSend, OrderCheck, CTrade or position-mutation API is present.
- The E3 submission switch is compile-time false.
- `PREPARED_HELD` is local intent evidence only; it is not risk approval or an order.
- `CAPTURE_ARMED` means recorder-ready only.

Use the PR #18 package's `IntegratedEA/STR1_IntegratedDemoObserver.ex5` and the owner runbook bundled with that artifact. Use the current branch's E3 acceptance matrix, not the older matrix copy embedded in the original CI ZIP. The selected artifact's `manifest.json` and `compile-results.json` are authoritative for its source commit, binaries and hashes.

## 2. Immediate owner test — data-only capture

Run one chart instance per instrument in the same Tickmill-Demo terminal. Use separate Run IDs and evidence folders.

1. Download and retain the exact PR #18 artifact. Verify the outer artifact SHA-256 and the inner `TickScalper_MT5_build.zip` SHA-256 against the download record/package documentation. Extract the package.
2. Copy `IntegratedEA/STR1_IntegratedDemoObserver.ex5` to the terminal data folder `MQL5/Experts/TickScalper/`. Refresh MT5 Navigator.
3. Attach it to the exact EURUSD Market Watch symbol. Repeat on the exact XAUUSD Market Watch symbol. Do not guess or normalise suffixes.
4. Set the account inputs exactly:
   - `InpBrokerProfile = STR1_PROFILE_TICKMILL_DEMO`
   - `InpAccountServer = STR1_SERVER_TICKMILL_DEMO`
   - `InpAccountLabel` = Raw Demo or Classic Demo to match the actual account
   - a unique `InpTesterId` (2–32 chars: letters, digits, underscore, hyphen)
   - descriptive `InpSessionLabel`, the actual PC timezone label, and truthful OS time-sync status
5. Keep the data-only inputs:
   - `InpEvaluateResearchSignals = false`
   - `InpExpectedInstrumentProfileId = ""`
   - `InpExpectedSymbol = ""`
   - all parameter, net-edge, protective-exit, tick-flag review, session, volatility, owner-risk and cost approvals = false
   - intent magic, volume, stop, target, max risk, max spread and max quote age = zero/default
6. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading option unchecked. Do not run E0/E1/E2 probes as part of this capture. Do not place manual orders.
7. Allow the capture to complete and detach cleanly. Record terminal build, exact symbol, account/server profile labels, tester/run IDs, date/time, source commit and EX5 SHA. Confirm no order, deal or position was created.

Do not enable research evaluation to test whether the EA loads. Candidate mode requires exact symbol/profile identity, calibrated approvals, a post-arm live quote, clean collector data and all session/volatility/exposure/cooldown gates.

## 3. Evidence required for each instrument

Preserve the following original files from `MQL5/Files/TickScalper/STR1_INTEGRATED_DEMO_EA_v0.1.0/`:

1. `raw_quotes`
2. `ontick_callbacks`
3. `poll_log`
4. `run_events`
5. `feature_samples`
6. `symbol_snapshot`
7. `run_summary`

Also include the complete MT5 Experts log covering attach through detach, saved EA `.set` inputs, a short test-notes file, and a screenshot showing the exact chart symbol and final state. Preserve one run folder per instrument. Do not edit, rename or merge the seven CSVs. Redact account numbers, personal identifiers, IP addresses and local device paths from shared screenshots/logs.

The run is **not PASS** merely because the EA attaches or displays ARMED. Require a clean final run summary, complete streams, no unresolved collector/recovery/queue/write fault, and zero orders/deals/positions. Keep failed or incomplete captures as evidence; do not repair or relabel them.

Upload each run separately using the E3 evidence section in [docs/GITHUB_WORKFLOW.md](GITHUB_WORKFLOW.md). Do not place two instruments or multiple runs in one folder.

## 4. Ordered acceptance after data-only runs

1. Review each instrument's quote flags, Bid/Ask consistency, collector/callback age, cursor continuity, duplicates/gaps, queues, flush and final reconciliation.
2. Replay exact-profile Tickmill-Demo EURUSD and XAUUSD data chronologically; keep instrument profiles and datasets separate.
3. Run the compiled E3 synthetic bridge probe in owner MT5, then test post-arm quote scheduling, held-intent telemetry and two-chart same-symbol lease contention under controlled conditions.
4. Separately complete E0 negative preflight and supervised DEMO BUY/SELL → acknowledgement/fill → initial server-side SL → close → flat History reconciliation.
5. Separately complete E1/E2 native terminal ledger, restart/crash, concurrency, duplicate/ambiguous outcome, risk-boundary and HALT/CLEAR tests.
6. Freeze per-instrument parameters and validate executable-side costs, net edge, protective exits and chronological out-of-sample performance.
7. Only after all prerequisites pass may a separate submission-capable DEMO integration be designed and reviewed. It must request E2 risk admission before E1 execution.

Each stage requires its own exact build/hash and owner evidence. A pass in one track does not close another.

## 5. Stop and release rules

Stop and retain evidence on wrong broker/server/account mode, unsupported symbol, stale quote, collector recovery fault, incomplete cursor, queue/file failure or INVALID/INCOMPLETE summary. Do not manually delete terminal lease variables. After an abnormal stop, verify no same-symbol instance remains, fully close/restart MT5 and reattach only after restart.

No LIVE execution, community distribution, 48-hour pilot or profitability claim is approved. Tickmill DEMO evidence cannot establish live slippage or live fill quality.
