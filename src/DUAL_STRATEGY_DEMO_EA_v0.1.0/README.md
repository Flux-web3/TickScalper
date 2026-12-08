# TickScalper Dual Strategy DEMO EA v0.1.0

Private owner-test EA for MT5. It contains two independently switchable strategies:

- **STR-01:** tick momentum.
- **STR-02:** session-conditioned momentum using completed M1 bars.

Each strategy has separate Magic Number ownership and cooldown state. Both share the E1/E2 account-risk governor, durable reservation ledger and order-execution adapter.

## Latest verified build

- [CI run 48093205537](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537)
- [Artifact 16181154668](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537/artifacts/16181154668)
- Source commit: `a2bbb16b11441bc39e137899951f8f5066cc9b06`
- MetaEditor/MT5 5.0.0.6380; 7/7 native targets compiled with zero errors and warnings.
- Automated tests: **161 passed**. Windows CryptoAPI signature interop passed.
- 58/58 packaged files independently matched their manifest hashes and byte counts.
- Dual EA SHA-256: `3B8EA26D4713F9BB02C8BC7F0BBC93E3A59975ED421530EAD58AFB0D42B30EA7`.

The build and automated tests do not prove broker fills, runtime account behaviour or profitability.

## Normal Inputs

| Input | Meaning | Default / limit |
|---|---|---|
| `InpAllowDemoTrading` | Main DEMO trading switch | OFF until both charts are ready |
| `InpEnableSTR01` | Enable STR-01 | ON |
| `InpEnableSTR02` | Enable STR-02 | ON |
| `InpEntryVolumeLots` | Requested size per entry | 0.01 lots; hard cap |
| `InpRiskPerTradePercent` | Max planned loss per trade | 0.25% of saved reference |
| `InpDailyLossLimitPercent` | Daily account loss stop | 10.00%; editable up to 10% |
| `InpMaxMarginUsePercent` | Maximum EA margin use | 4%; hard cap |
| `InpMaxOpenPositions` | Maximum EA-owned positions | 4; hard cap |
| `InpBrokerCostsReviewed` | Confirm cost estimates were reviewed | OFF until reviewed |
| `InpTradingCostReservePerLot` | Combined extra cost reserve per 1.00 lot, in account currency | 0.00; only if confirmed free |
| `InpResetRiskReferenceToCurrentEquity` | One-time flat-account risk reference reset | OFF |

Technical strategy thresholds and internal IDs are hidden from the normal Inputs tab.

## Behaviour and diagnostics

- The main switch, MT5 global Algo Trading, per-chart EA permission, account permission, broker-cost confirmation, account identity and risk checks must all pass before a new entry.
- There is no manual future start-time field. The EA becomes eligible once all permissions and safety checks pass.
- The on-chart status panel shows account/server, symbol, both strategy states, trading permissions, risk reference, cash daily-loss limit, cost review, signals, EA-owned positions and current block reason.
- Before requesting an order, the EA estimates the broker minimum-lot loss at the proposed stop. If it exceeds the per-trade allowance, the entry is rejected with both amounts displayed. The EA never increases size or risk to force a trade.
- Reservation reads no longer run on every market tick. Empty-symbol reconciliation is rate-limited, status messages distinguish an empty-symbol maintenance delay from an actual live-position management pause, and the account risk governor remains fail-closed.
- The exclusive shared ledger still validates the full policy and reservation before any new order.

## Account and safety limits

- Tickmill-Demo only; LIVE accounts are rejected.
- Hedging account only; Strategy Tester is rejected.
- EURUSD and XAUUSD chart instances in one MT5 terminal/account.
- 0.01 lots maximum per entry; 4% maximum margin use; four open positions maximum.
- Daily-loss maximum 10%; broker-side SL/TP and independent strategy ownership remain required.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) for the plain-language setup and [testing protocol](../../../docs/TESTING_PROTOCOL.md) for verification.

No LIVE use, community distribution or profitability claim is approved.
