# TickScalper

MT5 trading-strategy research and controlled DEMO execution project for EURUSD and XAUUSD.

## Current stage

PR #19 is the private dual-strategy owner-test EA, with independently switchable STR-01 and STR-02 strategies using the shared account-risk governor and execution adapter.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) remains open, draft and unmerged.
- Test only on a dedicated **Tickmill-Demo hedging account**.
- The separate no-trade startup acceptance stage is skipped. This stage is controlled DEMO order testing.
- Follow the [plain-language owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [testing protocol](docs/TESTING_PROTOCOL.md).

## Editable trading controls

The normal Inputs tab includes the requested lot size, per-trade risk, daily-loss limit, margin use, maximum open positions, combined total/per-symbol/per-strategy risk, cost reserve, spread, deviation, quote age and advanced STR-01/STR-02 settings.

**0.01 lots is the default, not an EA-level maximum.** The owner can request 0.05 lots or another broker-supported size. The EA validates the exact request against Tickmill's symbol minimum, maximum and volume step. It calculates the planned loss at the proposed stop and checks the selected risk and margin budgets. The requested lot is not silently reduced; an order that does not fit is declined with an explanation.

Default values are starting settings, not hardcoded ceilings. Broker contract rules and actual account margin remain authoritative.

## Applying shared policy changes

Changes to the shared risk and cost settings are applied while the account is flat, with pending orders and active EA reservations cleared and master trading OFF. The new **Apply Updated Risk Settings** checkbox updates the shared account policy without changing the saved equity reference. The separate **Reset Risk Reference to Current Equity** checkbox also changes that baseline.

Both charts must use the same shared settings. See the owner guide before applying changes.

## Permissions and diagnostics

Orders require:
1. Main DEMO trading switch ON on both charts.
2. The EA's **Allow Algo Trading** permission checked on both charts.
3. MT5 global **Algo Trading** ON.
4. Broker-cost confirmation and all broker/account/risk/quote/stop checks passing.

The chart status panel shows the three trading permissions, requested lots, cash-risk values, risk ceilings, margin, signals, EA-owned positions and current entry-block reason. There is no manual start-time input.

## Log review finding

The latest owner log showed an older **TickScalper-DualStrategyDemoEA** instance still running alongside the newer **DualStrategyDemoEA** instance. Remove the old instance from all charts before the next test. The log showed repeated legacy lock errors, risk-budget rejections from the newer build, quote-unavailable moments and generic invalid-input initialisations. It recorded no confirmed order submission or position fill.

## Safety and release boundary

- Tickmill-Demo only; LIVE accounts rejected.
- Hedging account required; Strategy Tester rejected.
- Exact broker lot rules, margin, risk and stop checks are enforced.
- Broker-side SL/TP and independent strategy ownership remain required.
- The shared reservation ledger remains exclusive and fail-closed.

The previous build is superseded by the current editable-limits source changes. Use only the new CI artifact after its compilation, regression tests and manifest verification succeed. A clean build does not prove broker fills, live risk behaviour or profitability.

No LIVE trading, community distribution, 48-hour pilot or profitability claim is approved.
