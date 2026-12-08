# TickScalper

MetaTrader 5 / MQL5 project researching and validating tick-based trading strategies for EURUSD and XAUUSD.

## Current build — 8 December 2026

The current private owner-test EA is **PR #19 — Dual Strategy DEMO EA**. It contains STR-01 and STR-02, each independently switchable, with separate trade ownership and shared account-risk/order-handling code.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) is open, draft and unmerged.
- [Verified build run 47884875174](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174) passed 7/7 native build targets with 0 errors and 0 warnings; 58/58 package files were verified.
- [Download artifact 16089670739](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174/artifacts/16089670739).
- Compiled MQL5 source commit: `bd8313b2b3d44dcd81728431854d5f4fa09236bc`.
- Dual EA SHA-256: `F029B6628FB508A1C7F9D306C37C11C05D90A9E4ED4C4B293D8AD8514E1C01B3`.

The build passed. **Broker execution and risk behaviour have not yet passed owner-terminal testing.**

## Current owner step — no-trade startup check

Use the [Dual Strategy DEMO EA owner test guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

For now:

- Use a dedicated Tickmill-Demo hedging account.
- Attach one EA instance to the exact EURUSD chart and one to the exact XAUUSD chart, in the same MT5 terminal.
- Keep `InpEnableMasterTrading=false`.
- Keep MT5 Algo Trading OFF and **Allow Algo Trading** unchecked.
- Confirm both charts initialise correctly and no order, deal or position is created.

Do not enable trade entry yet. The guide describes the exact installation and startup settings.

## Project parts and boundaries

| Part | Purpose | Current boundary |
|---|---|---|
| PR #19 dual-strategy EA | Runs STR-01 and STR-02 through shared E1/E2 risk and execution code | Private DEMO owner test; trading remains disabled |
| E1/E2 | Shared order-handling and account-risk code | Owner-terminal risk and execution acceptance still required |
| PR #18 E3 observer | Collects market data and records candidate/held-intent evidence | Separate read-only observer; cannot send orders |
| E0 harness | Tests a single mechanical DEMO order cycle | Older, separate test tool |
| v0.4.1/v0.4.2 observers | Historical/read-only market-data collection | Separate builds; not the PR #19 EA |

Do not transfer EX5 files, settings, hashes or test results between these different builds.

## Testing and evidence

See [the current testing protocol](docs/TESTING_PROTOCOL.md) for release gates and [the GitHub evidence workflow](docs/GITHUB_WORKFLOW.md) for how to save owner test evidence.

Build success is not proof of a successful broker order, safe risk behaviour, a market replay or profitability. The following remain outstanding:

- Daily-loss scenario tests, including deposits/withdrawals, fees, overnight positions, open gains/losses, corrected history and broker-day rollover.
- Independent STR-01 and STR-02 order/close tests, same-symbol ownership and broker-side protective stops.
- Restart/recovery, flat-history reconciliation, shared risk limits and uncertain-order handling.
- Separate EURUSD/XAUUSD data review, chronological replay, calibration, realistic costs, protective exits and out-of-sample validation.

## Release boundary

- No LIVE execution.
- No community distribution or 48-hour community pilot.
- No profitability, win-rate, latency or execution-quality claims beyond collected evidence.
- Do not turn on trade entry until the outstanding DEMO risk/execution checks pass and the owner explicitly approves the next test stage.

Keep evidence separate by broker, account mode, exact symbol and Run ID. Keep account details and credentials private; redact identifiers from shared logs and screenshots.

Historical observer, E0 harness, research and broker records remain in the repository and Notion archive. Use their procedures only when explicitly running those separate builds.