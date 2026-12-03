# STR-01 Integrated DEMO Observer v0.1.0

**Status:** PR [#18](https://github.com/Flux-web3/TickScalper/pull/18) is draft, open and unmerged.  
**Purpose:** Tickmill-Demo read-only quote capture, candidate-quality gating and local held-intent evidence.  
**Order route:** none. The E3 bridge does not invoke E1/E2; broker submission is compile-time disabled.  
**Instruments:** EURUSD and XAUUSD, using the exact Market Watch symbol for each run.

## Latest allowlisted build

The mandatory MT5 account allowlist is implemented and has passed CI:

- Source-policy tests: E1/E2 **75/75**, candidate **10/10**, integrated E3 **35/35** — **120/120** total.
- Native MetaEditor: **5/5 targets**, each **0 errors / 0 warnings**, MetaEditor/terminal **5.0.0.6368**.
- Package integrity: **38/38 manifest files** and all five EX5 hashes independently verified.
- The EA input `InpAuthorizedAccountNumber` must match the connected MT5 login and one of the seven owner-approved accounts embedded in this build. Blank, mismatched and unapproved accounts fail closed before capture starts.

Use the newest successful PR #18 build artifact. Its `manifest.json` and `compile-results.json` are authoritative for the exact source commit, compiler, file hashes and EX5 digests. The earlier artifact 14674731999 predates the allowlist and must not be distributed.

## Architecture and safety boundary

The EA reuses the v0.4.2 loss-aware CopyTicksRange collector, active-millisecond cursor/reconciliation, warm-up/priming, tick-flag/value checks, bounded queues, recovery, run identity, symbol snapshot, seven telemetry streams and final reconciliation.

The STR-01 candidate checks exact broker/instrument/symbol/source identity; distinct OnTick-callback and collector-committed quote ages; a qualifying Bid/Ask callback after `CAPTURE_ARMED`; clean collector state; confirmed OS time sync and a valid owner-approved broker-server-time session; tick-flag review; volatility approval; symbol exposure; held-intent overlap and cooldown.

E3 maps an approved candidate into the existing E1/E2 TradeIntent contract **for local `PREPARED_HELD` evidence only**. It does not call E1 or E2 and cannot submit, modify, cancel or close broker orders. `CAPTURE_ARMED` / `ARMED` means recorder-ready, not trading permission.

The per-symbol terminal lease uses atomic compare-and-set and a run-specific owner token. A lease that disappears during acquisition fails closed. Do not manually delete lease variables; after abnormal stop follow the terminal restart recovery in the runbook.

## Immediate next stage — owner data-only capture

Run separate EURUSD and XAUUSD captures on the same Tickmill-Demo terminal, with unique Run IDs and the exact broker symbols.

- `InpBrokerProfile = STR1_PROFILE_TICKMILL_DEMO`
- `InpAccountServer = STR1_SERVER_TICKMILL_DEMO`
- `InpAccountLabel` must match Raw Demo or Classic Demo
- `InpEvaluateResearchSignals = false`
- `InpExpectedInstrumentProfileId = ""` and `InpExpectedSymbol = ""`
- All strategy/model/tick-flag/session/regime/risk/cost approvals false
- Intent envelope values zero/default; MT5 Algo Trading OFF; EA Allow Algo Trading unchecked

The run must be marked `DATA_ONLY_UNBOUND`, must not generate candidates/intents, and must end with a clean summary, complete streams and zero orders/deals/positions. Do not enable research evaluation merely to test installation.

Follow the [owner terminal runbook](OWNER_TERMINAL_RUNBOOK.md) and current [E3 acceptance matrix](STR1_INTEGRATED_DEMO_ACCEPTANCE_MATRIX.md). The current GitHub evidence destination is documented in [docs/GITHUB_WORKFLOW.md](../../docs/GITHUB_WORKFLOW.md).

## Seven required evidence streams

Preserve the original per-run files: `raw_quotes`, `ontick_callbacks`, `poll_log`, `run_events`, `feature_samples`, `symbol_snapshot` and `run_summary`. Add complete Experts log, saved `.set`, run notes, exact source/EX5 hashes and a redacted screenshot. Upload one run per symbol to:

`evidence/project-owner/runtime-integrated-demo-e3/<TESTER-ID>/<RUN-ID>/`

An upload is not a PASS. Review collector integrity, tick flags, Bid/Ask, callback/collector ages, gaps/duplicates, queue/write/flush counters and final reconciliation.

## Gates after capture

1. Review both instrument datasets separately and run exact-profile chronological Tickmill-Demo replay.
2. Execute the E3 synthetic bridge probe in owner MT5; verify post-arm quote scheduling, held-intent telemetry and same-symbol lease contention.
3. Complete E0 negative preflight and supervised BUY/SELL → initial server-side SL → close → flat History lifecycle.
4. Complete E1/E2 owner-terminal ledger, restart/crash, concurrency, duplicate/ambiguous outcome, risk-boundary and HALT/CLEAR tests.
5. Freeze per-instrument parameters and approve executable-side costs/net edge and protective exits.
6. Only then design and separately review a submission-capable DEMO build with E2 risk admission before E1 execution.

The earlier PR #15 owner candidate probe (30/30) was run against a different binary using EURUSD synthetic fixtures. It is not a PR #18 owner-runtime pass, market replay, XAUUSD test or profitability evidence. LIVE execution, community distribution and a 48-hour pilot remain **NOT APPROVED**.
## Account access

Before the EA starts, enter the actual MT5 login number in `InpAuthorizedAccountNumber`. It must match the connected account and one of the seven owner-approved accounts embedded in this build. A blank, mismatched or unapproved number is rejected before capture starts. Future accounts require updating `Str1AccountLoginAllowlisted` in this observer source, updating `STR1_AccountAllowlist.mqh` for the separate E0/E1/E2 workstream, rerunning each policy suite and compiling both new builds. Account numbers are intentionally omitted from public instructions and run logs.
