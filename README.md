# TickScalper

MT5 strategy research and controlled DEMO execution for EURUSD and XAUUSD.

## Current stage

PR #19 contains the private owner-test EA with independently switchable STR-01 and STR-02 strategies using a shared account-risk governor and execution adapter.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) is open, draft and unmerged.
- Test only on a dedicated **Tickmill-Demo hedging account** in one MT5 terminal.
- Follow the [owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [current test protocol](docs/TESTING_PROTOCOL.md).

## Editable trading controls

**0.01 lots is the default, not an EA maximum.** The exact requested lot is checked against the broker's minimum, maximum and volume step. The EA does not silently resize it. An order is denied when that exact size exceeds the selected per-trade, total, symbol or strategy risk budget, configured cost reserve, or available margin.

Risk percentages, daily loss, margin use, open-position count, total/symbol/strategy risk, spread, deviation, quote age, order lifetime and strategy parameters are editable. The saved equity reference anchors the percentage-based cash limits. Applying updated policy preserves the reference; resetting it is a separate deliberate operation.

Account exposure is measured account-wide: manual and other-EA positions contribute to total/per-symbol risk, used margin and the position count. Any pending account order or unprotected/unmeasurable existing position blocks new entries until reconciled. STR-01 and STR-02 can hold separate positions on the same symbol on a hedging account, but each strategy can have only one active reservation per symbol.

## Execution and recovery

- Entry spread is checked before entry; it does not block a risk-reducing close. Closes still require a fresh quote, valid permissions and FOK.
- The daily-loss stop blocks new entries for the remainder of the broker-server day and is recalculated at the next broker-day rollover. It is separate from a persistent emergency HALT.
- The emergency HALT requires operator recovery after the cause is resolved, the account is flat and every reservation is released.
- On attach, check **BROKER SYMBOL PREFLIGHT** in the Experts log. This build requires price-bounded Request/Instant execution with FOK. Market/Exchange entry modes are deliberately rejected until a safe post-fill deviation/risk remediation path is implemented.
- The shared reservation ledger and risk checks remain fail-closed. Its 50,000-intent capacity and same-host FILE_COMMON lock are technical constraints, not owner-adjustable trading limits.

## Permissions

Orders require Allow DEMO Trading ON on both charts, **Allow Algo Trading** checked on both EA instances, MT5 global Algo Trading ON, reviewed broker costs and all account/quote/stop/risk/margin checks passing.

## Evidence boundary

The earlier owner log showed the old EA still running beside the newer build, repeated legacy lock errors and minimum-lot risk rejections. It contained no confirmed broker order submission or position fill. The latest source changes fix verified ledger/exit and daily-stop defects; a fresh native build is required before using it.

A successful compile and automated tests do not prove broker fills, runtime risk behaviour, correct live slippage or profitability. **LIVE use, community distribution and profitability claims are not approved.**
