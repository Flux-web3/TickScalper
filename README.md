# TickScalper

Native MetaTrader 5 / MQL5 tick-scalping research and execution-validation project for EURUSD and XAUUSD.

## Current workstream — 2 December 2026

**Next owner action:** validate the new **STR-01 Integrated DEMO Observer v0.1.0** in Tickmill-Demo, data-only mode, separately on EURUSD and XAUUSD.

- [PR #18 — Integrated DEMO EA](https://github.com/Flux-web3/TickScalper/pull/18) is draft, open and unmerged.
- The EA is read-only. It records/reconciles market data and can prepare local `PREPARED_HELD` intent evidence only after separate research approvals. It has no OrderSend/CTrade path and cannot open, modify or close broker positions.
- `CAPTURE_ARMED` / `ARMED` refers only to the recorder. It is not trading permission.
- Before the EA starts, users must enter their MT5 login in `InpAuthorizedAccountNumber`. It must match the connected account and one of the seven owner-approved IDs embedded in the build; no account numbers are listed in public documentation.\n- First owner runs must use `InpEvaluateResearchSignals=false`, blank expected symbol/profile, all approvals false and zero/default intent fields. No candidate or intent should be generated.
- The exact installation steps and settings are in [the owner terminal runbook](src/STR1_INTEGRATED_DEMO_EA_v0.1.0/OWNER_TERMINAL_RUNBOOK.md); current gates are in the [E3 acceptance matrix](src/STR1_INTEGRATED_DEMO_EA_v0.1.0/STR1_INTEGRATED_DEMO_ACCEPTANCE_MATRIX.md). Use the latest successful PR #18 artifact; its README, runbook and matrix are packaged together.

## Current architecture

| Track | Responsibility | Current boundary |
|---|---|---|
| STR-01 v0.4.2 observer | Historical/read-only data collection | Separate observer lineage; not the new integrated EA |
| E0 | Mechanical DEMO order harness | Independent execution lifecycle validation |
| E1/E2 | Shared execution adapter and account risk governor | Independent runtime and risk acceptance still required |
| STR-01 candidate | Tick-momentum signal evaluation | Research candidate; not independently execution-capable |
| E3 Integrated DEMO EA | Data collection, candidate gating and local held-intent telemetry | Tickmill-Demo only; non-submitting |

The E3 observer reuses the loss-aware collection pipeline and connects the candidate to the typed E1/E2 TradeIntent contract, but it does **not** invoke E1 or E2. Submission is compile-time disabled. Do not merge the boundaries or transfer test results between separate builds.

## Build and evidence rules

The latest allowlisted build passed 120/120 source-policy tests and compiled all five MetaEditor targets with 0 errors / 0 warnings. For every owner run, use the exact artifact's `manifest.json` and `compile-results.json` as the authority for source commit, checked-out commit, CI run, compiler version, EX5 SHA-256 values and package file hashes. Binaries from different artifacts are not interchangeable. The current allowlisted owner package is available from the latest successful [PR #18 build run](https://github.com/Flux-web3/TickScalper/actions/workflows/compile-mt5-native.yml). The pre-allowlist artifact 14674731999 must not be distributed. Save a local copy of the selected package.

A successful CI compile or source-policy suite is not owner-terminal runtime acceptance, a broker-fill result, a market replay, a profitability claim or release approval. See the [testing protocol](docs/TESTING_PROTOCOL.md) for the ordered gates and [evidence upload workflow](docs/GITHUB_WORKFLOW.md) for evidence handling.

## Release boundary

- No LIVE execution.
- No community distribution or 48-hour community pilot.
- No profitability, win-rate, latency or execution-quality claims beyond the evidence actually collected.
- Do not enable research candidate evaluation until profile-specific data quality, parameter set, net-edge model, protective-exit model, cost model, session/regime and owner-risk references have been approved.
- Keep evidence separate by broker, account mode, exact instrument and Run ID. Preserve original CSV/log bytes and redact account/device identifiers before sharing.

Historical observer and execution work remains documented in the project's versioned Notion archive and Git history. Dated snapshots are not current operating instructions unless explicitly linked from this README.
