# TickScalper

MT5 trading-strategy research and DEMO execution project for EURUSD and XAUUSD.

## Current stage

PR #19 is the private dual-strategy owner-test EA. It supports independent STR-01 and STR-02 trading through the shared account-risk and execution system.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) remains open, draft and unmerged.
- Test only on a dedicated **Tickmill-Demo hedging account**.
- The separate no-trade startup acceptance stage is skipped. The current stage is controlled DEMO order testing.
- Follow the [plain-language owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [testing protocol](docs/TESTING_PROTOCOL.md).

## Latest verified build

- [Native build run 48093205537](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537)
- [Build artifact 16181154668](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537/artifacts/16181154668)
- Source commit: `a2bbb16b11441bc39e137899951f8f5066cc9b06`
- MetaEditor/MT5: 5.0.0.6380
- Native compilation: **7/7 targets, 0 errors, 0 warnings**
- Automated tests: **161 passed** (E1/E2 82, STR-01 candidate 10, integrated DEMO 46, dual-strategy 18, licence issuer 5)
- Windows CryptoAPI signature interop passed.
- All **58/58** packaged files matched their SHA-256 hashes and byte counts.
- Dual EA file: `DualStrategyEA/DualStrategyDemoEA.ex5`
- Dual EA SHA-256: `3B8EA26D4713F9BB02C8BC7F0BBC93E3A59975ED421530EAD58AFB0D42B30EA7`
- Packaged MT5 ZIP SHA-256: `7BBBCE8876885DE922084E8E4842660403F125C2830FD19F0F10B1B8EDF30781`

This build supersedes earlier PR #19 EX5 artifacts. A successful compile and automated tests do **not** prove broker fills, runtime account behaviour or profitability.

## Owner-facing Inputs

The normal Inputs tab is now limited to the controls an owner needs:

| Input | Meaning | Default / limit |
|---|---|---|
| `InpAllowDemoTrading` | Main DEMO trading switch | OFF until both charts are configured |
| `InpEnableSTR01` | Enable STR-01 | ON |
| `InpEnableSTR02` | Enable STR-02 | ON |
| `InpEntryVolumeLots` | Requested size for one entry | 0.01 lots; hard cap 0.01 |
| `InpRiskPerTradePercent` | Maximum planned loss for one trade | 0.25% of saved reference |
| `InpDailyLossLimitPercent` | Account daily-loss stop | 10.00%; editable above 0 and up to 10% |
| `InpMaxMarginUsePercent` | Maximum margin used by this EA | 4%; hard cap |
| `InpMaxOpenPositions` | Maximum EA-owned positions | 4; hard cap |
| `InpBrokerCostsReviewed` | Confirm that broker costs were checked | OFF |
| `InpTradingCostReservePerLot` | Combined extra cost estimate per 1.00 lot, in account currency | 0.00; use zero only when confirmed |
| `InpResetRiskReferenceToCurrentEquity` | One-time reset of saved risk reference | OFF |

Technical strategy thresholds, IDs and execution internals are hidden from the normal Inputs tab. They are not intended for casual adjustment.

The daily-loss percentage is converted into a fixed account-currency amount when the account risk policy is bound. The saved reference equity and cash amount persist across restarts and are shared by both charts. Changing a bound risk setting requires the explicit reset procedure in the owner guide, while flat and with master trading OFF.

## Trading permissions and diagnostics

Orders require all of the following:

1. `InpAllowDemoTrading=true` on both chart instances.
2. The EA's **Allow Algo Trading** option checked on both charts.
3. MT5's global **Algo Trading** button ON.
4. Broker costs entered and `InpBrokerCostsReviewed=true`.
5. Tickmill-Demo, hedging, valid quote, spread, risk, margin and protective-stop checks all pass.

There is no longer a manual server start-time input. Trading may begin when the permissions and safety checks pass.

The on-chart status panel shows account/server, symbol, strategy status, all three trading permissions, risk reference, cash daily-loss limit, cost review, signals and EA-owned position count. It also explains common entry blocks, including when the broker minimum lot would exceed the configured cash-risk allowance.

## Preserved safety limits

- Tickmill-Demo only; LIVE accounts rejected.
- Hedging account required; Strategy Tester rejected.
- Maximum 0.01 lots per entry.
- Maximum 4% margin use.
- Maximum four EA-owned open positions.
- Maximum 10% daily loss.
- Independent STR-01 and STR-02 Magic Number ownership.
- Broker-side stop-loss and take-profit required.

The shared reservation ledger remains exclusive and fail-closed. Empty-position reconciliation and policy synchronisation no longer run on every market tick. The risk governor still performs the account-wide reservation checks before a new order.

## DEMO sequence

1. STR-01 alone on both symbols.
2. STR-02 alone on both symbols.
3. Both strategies together.

Run broker-order, position ownership, protection, exit, restart, ledger and daily-loss checks alongside this sequence. Do not force a signal or deliberately lose 10% to test the daily stop.

No LIVE trading, community distribution, 48-hour pilot or profitability claim is approved.
