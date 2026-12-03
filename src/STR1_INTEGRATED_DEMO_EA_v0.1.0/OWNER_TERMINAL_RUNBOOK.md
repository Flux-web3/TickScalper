# STR-01 Integrated DEMO EA — Owner Terminal Runbook

**Build:** STR1_INTEGRATED_DEMO_EA_0.1.0  
**Use:** Tickmill-Demo read-only market-data capture and (later, only after separate approval) research-candidate observation.  
**Order submission:** absent. The EA has no broker order-send or position-modification path.

## 1. Install the compiled Expert Advisor

1. Download the CI build archive and extract it.
2. Copy **IntegratedEA/STR1_IntegratedDemoObserver.ex5** to the MT5 data folder at **MQL5/Experts/TickScalper/**.
3. In MT5, open Navigator and Refresh (or restart the terminal if the file is not listed).
4. Attach **STR1_IntegratedDemoObserver** to one chart for EURUSD and one chart for XAUUSD, using the actual Tickmill Market Watch symbol names. The same terminal may run one instance per symbol; duplicate instances for one symbol are refused by an atomic terminal-global-variable lease, including simultaneous chart initialization. The lease carries a per-run owner token, so an old chart cannot clear a newer instance's lease during deinitialization. If the lease variable disappears during acquisition, the new chart fails closed; do not delete lease variables manually while an observer may still be running.

   **Abnormal-stop recovery:** first confirm that no same-symbol chart/EA instance is still active. Do not manually clear the terminal global variable. Normal EA deinitialisation releases its token; if the EA stopped abnormally and the lease remains occupied, fully close and restart the MT5 terminal. The lease is a temporary terminal global and is automatically removed when the terminal shuts down. Reattach only after restart and confirm the old chart is no longer running.

The .ex5 is the runtime file. The .mq5, .mqh, compiler logs and manifest shipped beside it are source/provenance evidence and are not needed for the terminal to load the already-compiled EA.


## 2. Account access check (required)

In the EA Inputs tab, enter your **actual MT5 account number** in `InpAuthorizedAccountNumber`. The number must match the account currently logged into the terminal and must be on the owner's approved allowlist. If it is blank, typed incorrectly, or not approved, the EA stops before creating files or starting a run. The seven approved account numbers are built into this version; future additions require a new reviewed build. Do not share account numbers in screenshots or run evidence.

## 3. Required broker and operator metadata

In the EA Inputs tab, set the following values to match the terminal/account actually being used:

| Input | Required value |
|---|---|
| InpBrokerProfile | STR1_PROFILE_TICKMILL_DEMO (required; LIVE is rejected) |
| InpAccountServer | STR1_SERVER_TICKMILL_DEMO |
| InpAccountLabel | STR1_ACCOUNT_LABEL_RAW_DEMO or STR1_ACCOUNT_LABEL_CLASSIC_DEMO, matching the actual account type |
| InpTesterId | Owner-assigned unique ID, 2–32 characters; letters, digits, underscore and hyphen only |
| InpSessionLabel | Best descriptive label for the observation period; it is metadata, not the candidate session-time gate |
| InpPcTimezoneLabel | Actual PC timezone, e.g. UTC+1 Lagos |
| InpOsTimeSync | STR1_TIMESYNC_CONFIRMED_ON only when OS time synchronisation is enabled and verified; otherwise select the truthful value |

The EA independently verifies the account is DEMO, the company identifies Tickmill, and the connected server is exactly Tickmill-Demo. It accepts EURUSD and XAUUSD symbol prefixes only. Do not run it on a LIVE account or a different broker/server.

## 4. First run: data capture only

Keep these settings unchanged for the first observer run:

- InpEvaluateResearchSignals = false.
- Leave InpExpectedInstrumentProfileId and InpExpectedSymbol blank. That is allowed only while research evaluation is disabled; the run is labelled DATA_ONLY_UNBOUND.
- Keep every approval switch false: parameter-set, expected-net-edge model, protective-exit model, tick-flag profile review, approved session window, volatility regime, owner risk inputs and cost model.
- Keep the intent envelope values at zero/default. No intent should be prepared in data-only mode.

This configuration collects and reconciles ticks without creating directional candidate or intent evidence. The InpMaxFeatureHorizonMs=0 default is deliberately uncalibrated and also fails candidate configuration validation.

When research evaluation is enabled in a future, separately reviewed run, the exact symbol and owner-assigned instrument-profile ID become mandatory. The EA also requires:
- `InpOsTimeSync = STR1_TIMESYNC_CONFIRMED_ON`; an unconfirmed host clock blocks candidate eligibility because `TimeTradeServer()` is calculated using terminal/PC time.
- A valid, current owner-approved broker-server-time session window ([start,end)); overnight windows are supported. Equal start/end values block the window. The owner must account for broker server-time/DST changes.
- A qualifying Bid/Ask OnTick callback after `CAPTURE_ARMED`; callbacks seen during warm-up or priming are discarded for candidate eligibility.
- Quote age since the most recent quote committed by the reconciled CopyTicksRange collector to be within the configured maximum.
- Collector integrity, reviewed tick flags, approved volatility range/regime, no position or pending order on the symbol, no unexpired locally held intent, and elapsed cooldown. A stale quote invalidates an existing held intent immediately.
- Explicit parameter, net-edge, protective-exit, cost-model and owner-risk references.

Do not turn on research evaluation merely to test whether the EA loads. Complete profile/data-quality review and strategy calibration first.

## 5. What “ARMED” means here

CAPTURE_ARMED and the chart status ARMED refer only to the read-only recorder after its warm-up, quote-cursor priming and stream checks pass. They do not mean that trading is armed. The EA has no OrderSend, CTrade, E1 execution-adapter or E2 risk-governor route.

Even when a future research configuration passes its gates, the only output from this build is a locally held PREPARED_HELD TradeIntent record. No broker request is made.

## 6. Evidence files

Open MT5 **File → Open Data Folder**, then go to **MQL5/Files/TickScalper/STR1_INTEGRATED_DEMO_EA_v0.1.0/**.

Each run gets a unique Run ID in its filenames. Do not rename files before sharing them. Preserve at least:
- raw_quotes — committed tick data.
- ontick_callbacks — callback sequence, callback timing and observed quote snapshots.
- poll_log — collection/reconciliation results, request splits and recovery state.
- run_events — lifecycle, feed transitions and candidate/held-intent events.
- feature_samples — feature, age, candidate and bridge state.
- symbol_snapshot — broker symbol metadata captured at start.
- run_summary — final stream/collector integrity disposition.

Also preserve the MT5 Experts log covering attachment and detachment. Share the complete run folder for each symbol, plus the run ID and the compiled EA SHA-256 from the manifest. Do not share account numbers, passwords, investor credentials or unrelated terminal data.

## 7. Stop conditions

Remove the EA and retain the output when the terminal/server identity is wrong, the symbol is not supported, the cursor reports an incomplete/faulted run, quote age becomes stale, file/queue integrity fails, or the run ends as INVALID / INCOMPLETE_DATA_RECOVERY. Do not treat a failed or incomplete data capture as strategy evidence.

## 8. Promotion boundary

This observer build is not the submission-capable Integrated DEMO EA. Separate gates remain for E0 entry/initial-SL/close/History lifecycle, E1/E2 owner-terminal risk ledger/restart/concurrency/HALT tests, exact-profile Tickmill-Demo replay, cost/net-edge calibration and protective-exit validation. A later build must explicitly integrate E2 reservation followed by E1 submission and must undergo a separate review. LIVE execution and community distribution are not approved.
