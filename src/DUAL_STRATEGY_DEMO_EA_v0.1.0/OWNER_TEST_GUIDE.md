# TickScalper Dual Strategy DEMO EA — owner guide

## Important

This build is for a dedicated **Tickmill-Demo hedging account only**. Never attach it to a LIVE account. The old no-trade startup test is skipped; this stage is for controlled DEMO order testing.

Latest verified build: [run 48093205537](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537) · [artifact 16181154668](https://github.com/Flux-web3/TickScalper/actions/runs/48093205537/artifacts/16181154668)

Source commit: `a2bbb16b11441bc39e137899951f8f5066cc9b06`  
Dual EA SHA-256: `3B8EA26D4713F9BB02C8BC7F0BBC93E3A59975ED421530EAD58AFB0D42B30EA7`

The native build passed 7/7 targets with zero errors and warnings. All 161 automated tests passed. Broker order fills still need to be checked on your MT5 DEMO account.

## 1. Prepare MT5

1. Log in to your Tickmill-Demo **hedging** account.
2. Use one MT5 terminal and start with no unrelated open positions or pending orders.
3. Open the exact EURUSD and XAUUSD Market Watch symbols.
4. Copy `DualStrategyEA/DualStrategyDemoEA.ex5` into `MQL5/Experts/TickScalper/`.
5. Refresh Navigator → Expert Advisors.
6. Attach one EA to EURUSD and one EA to XAUUSD. Both charts must use the same account and terminal.

## 2. The settings you need to understand

The normal Inputs tab now contains only the owner controls:

| Setting | What it does | Start with |
|---|---|---|
| **Allow DEMO Trading** (`InpAllowDemoTrading`) | Main ON/OFF switch for new orders | OFF while configuring; ON on both charts for testing |
| **Enable STR-01** (`InpEnableSTR01`) | Turns Strategy 1 on/off | ON |
| **Enable STR-02** (`InpEnableSTR02`) | Turns Strategy 2 on/off | ON |
| **Entry Volume** (`InpEntryVolumeLots`) | Requested size for each trade | 0.01 lots; hard maximum 0.01 |
| **Risk per Trade** (`InpRiskPerTradePercent`) | Maximum planned loss for one trade | 0.25% of the saved reference |
| **Daily Loss Limit** (`InpDailyLossLimitPercent`) | Stops new trading after the account loss limit | 10.00%; editable above 0 and up to 10% |
| **Maximum Margin Use** (`InpMaxMarginUsePercent`) | Caps the account margin used by this EA | 4%; hard maximum |
| **Maximum Open Positions** (`InpMaxOpenPositions`) | Caps the number of EA-owned positions | 4; hard maximum |
| **Broker Costs Reviewed** (`InpBrokerCostsReviewed`) | Confirms you checked the trading costs | OFF until checked |
| **Trading Cost Reserve per Lot** (`InpTradingCostReservePerLot`) | Combined extra commission, swap, fees and slippage estimate for 1.00 lot, in your account currency | 0.00 only if you confirmed there are no such costs |
| **Reset Risk Reference** (`InpResetRiskReferenceToCurrentEquity`) | One-time reset of the saved risk baseline | OFF normally |

The detailed strategy thresholds and internal numbers are hidden. You do not need to change them.

### Why a trade might still be skipped

Your risk setting controls the maximum permitted cash loss, not the number of trades. For example, if your saved reference is $100, a 0.25% risk allowance is $0.25. The EA checks what the broker's minimum lot would lose at the proposed stop. If 0.01 lots would risk more than your allowance, it will skip that trade and display the estimated loss and allowed amount. It will not increase your lot size or risk to force an entry.

## 3. Check costs and risk

1. Keep the same risk, daily-loss, margin and cost settings on both charts.
2. Use **10.00** for the daily-loss limit unless you deliberately choose a lower value.
3. Find your actual Tickmill commission, swap and other charges. Enter a combined conservative cost estimate in the account currency for 1.00 lot.
4. Turn **Broker Costs Reviewed** ON only after checking the figures.
5. Keep volume at or below 0.01 lots, margin at or below 4%, and maximum positions at or below four.

A zero cost reserve does not mean trading is free. The EA's saved daily-loss reference and cash threshold remain fixed across restarts. The reference does not automatically reset at the start of a new broker day.

### Changing the saved risk reference or a bound risk setting

Do this only while the account is flat:

1. Confirm there are no open positions, pending orders or active EA reservations.
2. Turn OFF MT5's global Algo Trading button and set **Allow DEMO Trading** OFF on both charts.
3. Set the desired risk and cost settings identically on both charts.
4. On the first chart only, set **Reset Risk Reference to Current Equity** ON and reinitialise that chart.
5. Check Toolbox → Experts for a successful rebind and READY message.
6. Set the reset option back OFF on the first chart. Leave it OFF on the second chart.

The reset is refused if trading is enabled or if there are positions, pending orders or active reservations. Do not manually delete or edit files under MT5 Common Files.

## 4. Turn on trading

Orders need all three permissions:

1. **Allow DEMO Trading** ON in the EA Inputs on both charts.
2. **Allow Algo Trading** checked in the EA properties on both charts.
3. MT5's global **Algo Trading** toolbar button ON.

Also make sure Broker Costs Reviewed is ON, and all Tickmill-Demo, hedging, quote, spread, margin, risk and stop checks pass.

There is no manual server start-time field in this build. Once the permissions and safety checks pass, the EA is eligible to trade.

## 5. Read the chart status panel

The panel on each chart shows:

- Which account, server and symbol the EA is using.
- Whether master trading, STR-01 and STR-02 are ON or OFF.
- Whether MT5, the chart EA and the broker account allow algorithmic trading.
- Your saved risk reference and cash daily-loss limit.
- Whether broker costs have been reviewed.
- Whether each strategy currently has a signal.
- How many EA-owned positions are open and the maximum allowed.
- The reason an order is currently blocked.

If the panel says the broker's minimum lot risks more than the per-trade allowance, the EA is following your risk setting correctly; it is not a software failure.

## 6. Run the tests

Use the two charts for each stage:

1. **STR-01 only:** turn STR-01 ON and STR-02 OFF on both charts. Observe its natural EURUSD and XAUUSD entries, stops, exits and history.
2. **STR-02 only:** turn STR-01 OFF and STR-02 ON on both charts. Repeat the checks.
3. **Both together:** turn both ON on both charts. Check that their trade ownership remains separate and the shared account limits apply.

Do not force trades or place duplicate orders manually. A period without a qualifying signal is “no signal”, not a failed order test. After attaching or restarting the EA, STR-02 waits for the next newly completed M1 candle.

## 7. Safety and records

Keep the EA running while it has open positions or unresolved trade/close operations. Stop new entries if the panel or Experts log reports UNKNOWN, a persistent HALT, missing protective stop, stale quote, ownership mismatch or unreconciled trade. Never retry an order with an uncertain result.

Save both chart Experts logs, both `.set` files, screenshots of Inputs and the chart, exact symbols, MT5 build, Run IDs, source commit and EA file hash. For every trade, record order/deal/position IDs, lots, entry/exit prices, SL/TP, costs, slippage and final state. Redact account numbers before sharing logs.

**This is private DEMO testing only. LIVE trading, community distribution and profitability claims are not approved.**
