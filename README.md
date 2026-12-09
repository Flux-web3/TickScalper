# TickScalper

MT5 strategy research and controlled DEMO execution for EURUSD and XAUUSD.

## Current stage

PR #19 contains the private owner-test EA with independently switchable STR-01 and STR-02 strategies using a shared account-risk governor and execution adapter.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) remains open, draft and unmerged.
- Test only on one dedicated **Tickmill-Demo hedging account** in one MT5 terminal.
- Follow the [owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [current testing protocol](docs/TESTING_PROTOCOL.md).

## Editable trading controls

**0.01 lots is the default, not an EA maximum.** The exact requested lot is checked against the broker's minimum, maximum and volume step. The EA never silently resizes it. An order is denied when that exact size exceeds the selected per-trade, total, symbol or strategy risk budget, cost reserve, or available margin.

Risk percentages, daily loss, margin use, open-position count, total/symbol/strategy risk, spread, deviation, quote age, order lifetime, position-confirmation timeout and strategy parameters are editable. The saved equity reference anchors percentage-based cash limits.

Account exposure is measured account-wide. Manual and other-EA positions contribute to total/per-symbol risk, used margin and the position count. Any pending account order or unprotected/unmeasurable existing position blocks new entries until reconciled. STR-01 and STR-02 can hold separate positions on one symbol on a hedging account, but each strategy can have only one active reservation per symbol.

## Execution and recovery

- Request/Instant entries use FOK and the configured deviation before submission.
- Market Execution entries are supported only when the symbol explicitly supports FOK. The broker chooses the fill price; deviation is checked again after the fill, not guaranteed before it. If the actual fill breaches the deviation or risk checks, the EA records UNKNOWN and a persistent HALT. It does **not** auto-close that uncertain position; broker-side SL/TP remains attached and the owner must reconcile/close it manually.
- Exchange, unknown and Market-without-FOK modes are rejected. Check **BROKER SYMBOL PREFLIGHT** on both charts before enabling trading.
- Position visibility is checked for an editable timeout (3 seconds by default). If it remains unconfirmed, the EA halts for manual reconciliation rather than retrying.
- Entry spread does not block a risk-reducing close. Closes still require a fresh quote, permissions and FOK.
- The daily-loss stop blocks new entries for the remainder of the broker-server day. It is separate from a persistent execution-integrity HALT and does not close open positions.

The shared reservation ledger remains fail-closed. Its 50,000-intent capacity and same-host FILE_COMMON lock are technical constraints, not trading-risk limits. Long-duration, high-volume production needs tested ledger archiving/compaction and a multi-host coordination design.

## Permissions and release boundary

Orders require Allow DEMO Trading ON on both charts, **Allow Algo Trading** checked on both EA instances, MT5 global Algo Trading ON, reviewed broker costs, and all account/quote/stop/risk/margin checks passing.

The previous owner log contained no confirmed order submission or position fill. Current CI compilation and source tests do not prove broker fills, runtime risk behaviour, live slippage or profitability. **LIVE use, community distribution and profitability claims are not approved.**
