# TickScalper Independent Chart DEMO EA v1.0.0 — Owner Guide

## 0. Safety boundary and what this release changes

This is a private **Tickmill-Demo retail-hedging** build. Do not attach it to a LIVE account or use MT5 Strategy Tester. It is retail MT5 tick scalping, not exchange-colocated HFT. Strategy thresholds are research/engineering starting values, not proven profitable settings.

**This release makes every EA chart instance independent.** Each chart gets its own identity, strategy magic numbers, daily-loss threshold, risk budgets, equity reference, cost reserve, reservation ledger, policy binding and emergency HALT. A HALT or risk-policy mismatch on one chart does not stop a different chart instance.

The broker account itself is still one account. MT5 global Algo Trading, broker trade permission, actual account balance/equity and actual free margin are shared broker/terminal facts. The EA checks the broker's real free margin before accepting an order; that final broker constraint does not merge the charts' risk accounting or ledgers.

The EA sends no fixed take-profit. It attaches a broker-side initial SL, can close early on a confirmed adverse tick reversal, and tightens an identified position's SL with server-side trailing. Neither reversal exits nor trailing guarantee a profitable or exact exit price.

Do not install until the PR's native MetaEditor build, regression suite and artifact manifest all pass for the exact source commit. A changed source commit invalidates any older EX5.

## 1. What is independent on every chart

Every attachment has a unique chart instance identity. `InpChartInstanceId=AUTO` uses the chart's MT5 ChartID. The EA derives two distinct magic numbers from that identity:

- One magic number for this chart's STR-01 positions.
- One magic number for this chart's STR-02 positions.

You do not need to create or copy magic numbers yourself. The Experts log prints the chart ID and both derived magic numbers during initialization.

Each instance owns and manages:

- Its Allow DEMO Trading switch and STR-01 / STR-02 switches.
- Requested lot size and risk per trade.
- Its own daily-loss threshold and daily PnL calculation.
- Its own maximum total, symbol and strategy open-risk limits.
- Its own margin budget and maximum open-position count.
- Its own Trading Cost Reserve per Lot and Broker Costs Reviewed switch.
- Its own saved equity reference and risk-policy binding.
- Its own durable reservation ledger, lock, pending-fill confirmations and cooldowns.
- Its own persistent emergency HALT / kill switch and maintenance actions.

The governor filters positions, pending orders, reservations, history deals and floating PnL by the two magic numbers belonging to the current instance. It does not include another chart's TickScalper positions or losses in this chart's limits.

### Chart identity rules

- **Recommended default:** leave `InpChartInstanceId=AUTO`. Every distinct chart receives its own identity automatically.
- Use a unique explicit token only if you need to preserve the same chart identity when recreating or moving a chart. Example tokens: `GOLD_A`, `EUROPE_EURUSD`. They must be 3–48 letters, numbers, underscores, hyphens or dots.
- Never use the same explicit token on two different charts. The EA takes an exclusive lease in MT5 `FILE_COMMON`; a second attachment with the same identity on the same Windows host is rejected.
- Keep the same explicit token when replacing the EX5 or reattaching the same logical chart. Changing the ID creates a new independent ledger and does not inherit the previous instance's position/risk history.

The lease coordinates MT5 terminals that share this Windows host's `FILE_COMMON` folder. It is not a distributed lock between different VPSs or computers. Do not run separate independent installations on different computers against the same account and assume their files coordinate.

## 2. Per-chart settings and defaults

All limits below belong to the chart instance on which you set them. You may set different values on EURUSD, XAUUSD or any additional supported chart.

| Input | Default | What it controls |
|---|---:|---|
| `InpInstanceDailyLossLimitPercent` | **5.0%** | Daily realised PnL plus negative floating PnL for this chart's STR-01/02 positions |
| `InpRiskPerTradePercent` | 0.25% | Maximum planned stop risk for each new trade from this chart |
| `InpTotalOpenRiskPercent` | 20% | Combined stop/current-adverse exposure for this chart's own positions and reservations |
| `InpPerSymbolRiskPercent` | 20% | Symbol risk ceiling for this chart |
| `InpPerStrategyRiskPercent` | 20% | Separate STR-01 / STR-02 risk ceiling for this chart |
| `InpMaxMarginUsePercent` | 30% | This chart's planned margin budget, measured against its own saved equity reference |
| `InpMaxOpenPositions` | 8 | Maximum positions/reservations owned by this chart's two strategy magic numbers |
| `InpTradingCostReservePerLot` | 0.0 | Account-currency cost reserve used only by this chart |
| `InpBrokerCostsReviewed` | OFF | Turn ON only after reviewing charges for this chart's exact broker symbol |

The 5% daily-loss setting means that **this chart stops accepting additional entries** once its own daily realised PnL plus negative floating PnL reaches the configured threshold. Another chart can continue under its own separate limit, provided MT5's global Algo Trading and the broker still permit trading.

The daily-loss threshold is not a guaranteed maximum loss and it does not automatically liquidate existing positions. Existing positions remain under their own broker-side initial SL, trailing and max-hold logic. Gaps, slippage, partial fills and broker execution can exceed the configured amount. The daily calculation uses the broker-server calendar day and is reset by the next broker-server day.

### Equity reference

Each instance saves its own equity reference when that instance's risk policy is first established. It does not inherit another chart's policy binding. The first baseline uses the account balance snapshot available when that chart establishes its policy. If you deliberately need to reset one chart's baseline, use `InpResetRiskReferenceToCurrentEquity` as a one-time maintenance action while that chart's entries are OFF, MT5 global Algo Trading is OFF, and the chart has no owned positions, pending orders or active reservations.

The saved baseline is private to that chart instance. Resetting one chart's reference does not reset another chart's reference.

### Broker costs

`InpBrokerCostsReviewed` is a per-chart acknowledgement. Review the exact symbol Specification and your actual commission/swap/fee evidence before turning it ON for that chart. `InpTradingCostReservePerLot` is also per chart; it does not need to match the value on another chart. Do not enter zero just because commission, swap, fees or slippage are unknown.

## 3. Install the new EA build

1. Keep MT5 global **Algo Trading OFF**.
2. Confirm the logged-in account is **Tickmill-Demo** and the account margin mode is **Retail Hedging**.
3. Check the Trade tab and History for open positions, pending orders and previous TickScalper fills. Do not delete ledger files or force-clear an unresolved HALT.
4. Download the CI artifact for the exact PR/source commit you intend to test. Extract the outer ZIP, then extract the inner `TickScalper_MT5_build.zip`.
5. From the extracted package, use only `DualStrategyEA/DualStrategyDemoEA.ex5`. Keep `OWNER_TEST_GUIDE.md`, `README.md`, `compile-results.json` and `manifest.json`.
6. In MT5 choose **File → Open Data Folder → MQL5 → Experts**. Create `TickScalper` if needed and copy the EX5 into `MQL5/Experts/TickScalper/`.
7. In Navigator → Expert Advisors, right-click and choose **Refresh**.
8. Open the exact broker symbol chart. Attach one EA instance to that chart. Attach another instance to another chart if you want a second independent risk profile.
9. Keep each chart's EA input **Allow DEMO Trading** OFF for the initial configuration and checks.
10. Verify the Experts tab prints a unique `CHART INSTANCE IDENTITY` line with different instance IDs and magic numbers for different charts, and `TICKSCALPER INDEPENDENT CHART EA v1.0.0 READY` when initialization succeeds.

Do not install E0 harnesses, compile probes, the old STR-01 integrated observer, the prior PR #22 fixed-magic build, or any archived EX5 as this release.

## 4. Configure each chart separately

Open the EA Properties → Inputs window for each chart. Set that chart's values independently. You do not need to copy risk or cost settings from another chart.

| Inputs group | Controls |
|---|---|
| 01 — Basic Trading | Chart Instance ID; Allow DEMO Trading; STR-01/STR-02 switches; Entry Volume; Risk per Trade |
| 02 — This Chart Risk Limits | Broker Costs Reviewed; Trading Cost Reserve per Lot; Instance Daily Loss Limit %; Max Margin Use %; Max Open Positions; Total / Symbol / Strategy Open Risk % |
| 03 — Tick Feed and Execution | Quote Age; Entry Deviation; Max Spread; order-intent lifetime; confirmation timeout; management timer; tick buffer and cursor capacity |
| 04 — STR-01 | Lookback; minimum displacement; persistence; velocity; spread; inter-tick gap; feature horizon; cooldown |
| 05 — STR-02 | Lookback; impulse; persistence; velocity; spread; inter-tick gap; feature horizon; pullback minimum/maximum; resume amount; setup age; cooldown |
| 06 — Stops and Exits | Initial SL override; reversal-exit switch and thresholds; trailing activation/distance/step; modification interval; maximum hold |
| 07 — This Chart Maintenance | Apply Updated Risk Settings; Reset Risk Reference; Clear Persistent Emergency HALT; Reconcile Unconfirmed Submissions; legacy migration inputs |

### Default strategy and stop parameters

| Setting | Default |
|---|---:|
| STR-01 lookback | 12 quote changes |
| STR-01 displacement / persistence | 4 ticks / 0.72 |
| STR-01 minimum velocity | 4 ticks per second |
| STR-02 impulse / persistence | 6 ticks / 0.70 |
| STR-02 pullback range | 2–8 ticks |
| STR-02 continuation resume | 2 ticks |
| Maximum signal age at submission | 500 ms |
| Initial server SL | EURUSD: 10 trade ticks; XAUUSD: 100 trade ticks (automatic profile) |
| Initial SL override | Positive number overrides this chart; 0 keeps the symbol default |
| Tick-reversal exit | ON; 6 quote changes; 4 adverse ticks; persistence 0.65; adverse velocity 2 ticks/sec |
| Trailing activation / distance / step | 12 / 8 / 2 trade ticks |
| Maximum holding time | 60 seconds |

These are starting values, not statistically validated parameters. MT5 trade ticks use `SYMBOL_TRADE_TICK_SIZE`, not a pip conversion. Broker stop/freeze levels may require a wider stop. The EA calculates the actual planned risk using the exact requested lot and blocks unsafe requests rather than silently shrinking the lot.

Save each chart's Inputs using EA Properties → Inputs → **Save**. Use a separate `.set` file for each chart and keep the filenames distinct (for example `tickscalper-eurusd-v1.set` and `tickscalper-xauusd-v1.set`). Do not load a preset from the old fixed-magic build.

## 5. One-time migration from the previous shared-ledger EA

The previous PR #22 build used fixed magic numbers `8600101` / `8600201` and one account-wide ledger/HALT. The new independent build deliberately refuses to start while it detects any unresolved old shared HALT, active old reservation, or open/pending order carrying either old magic number.

This is intentional: we must not strand an old position by placing it in a new chart ledger where its existing reservation cannot be recognised.

### Step A — reconcile old reservations, one symbol at a time

1. Keep MT5 global Algo Trading OFF.
2. On the chart for the old EURUSD test symbol, attach the new EA with `InpAllowDemoTrading=OFF` and `InpReconcileLegacyAccountSubmissions=ON`. Leave all other maintenance switches OFF.
3. Read the Experts log for both old STR-01 and STR-02 reconciliation results. The EA checks the old magic numbers for the symbol on that chart only.
4. Turn `InpReconcileLegacyAccountSubmissions` OFF before reinitialising or moving to the next chart.
5. Repeat on the old XAUUSD test symbol.
6. If a reservation is still not resolved, or there is a visible position/order, stop and reconcile the actual broker order/deal history. Do not delete the ledger, change magic numbers manually, or claim that an absent position means the old order never filled.

The old account-wide HALT may still block initialization after Step A. That is expected until the old state is fully reconciled.

### Step B — clear the legacy account-wide HALT once

Only after **the entire broker account** has no open positions, no pending orders, and every old account-wide reservation is RELEASED:

1. Keep MT5 global Algo Trading OFF.
2. On one chart, set `InpAllowDemoTrading=OFF` and `InpClearLegacyAccountHalt=ON`. Leave every other maintenance action OFF.
3. Reinitialise the EA. The old governor attempts to clear only the legacy account-wide HALT and only if its old ledger and broker account satisfy the flat-state checks.
4. Read the Experts output. If it says the old HALT was not cleared, stop and send the message. Do not delete the old `FILE_COMMON` folder.
5. Turn `InpClearLegacyAccountHalt` OFF and reinitialise that chart again.

The legacy migration is the only one-time account-wide transition. Once it is complete, all new chart instances use their own `TickScalper\\ChartInstances\\<instance-hash>` namespace and their own independent HALT/ledger.

### Ordinary maintenance after migration

The following maintenance inputs apply **only to the current chart instance**:

- `InpApplyUpdatedRiskSettings`: rebind this chart's policy after its own positions, pending orders and reservations are flat/released. Global Algo Trading and this chart's Allow DEMO Trading must be OFF.
- `InpResetRiskReferenceToCurrentEquity`: reset only this chart's reference. Use while its own trading is OFF and it has no owned positions, orders or reservations.
- `InpClearPersistentEmergencyHalt`: clear only this chart's HALT, and only after its own positions/orders are reconciled and its reservations are released.
- `InpReconcileUnconfirmedSubmissions`: reconcile only this chart's strategy magic numbers against broker history.

Only one one-time maintenance input may be enabled per initialization. Turn it OFF and reinitialise the chart again after the action. Do not change another chart's maintenance inputs as part of this operation.

## 6. What remains genuinely shared

Only broker/terminal facts remain shared:

- MT5's global Algo Trading toolbar switch. When OFF, no chart EA can submit or modify broker orders, regardless of its own input.
- Broker/account trade permission and the Tickmill-Demo account itself.
- Actual broker account balance/equity and actual available/free margin. The EA's final margin check uses the broker's real free margin so independent chart budgets cannot request more margin than the account has available.

These shared facts do not cause charts to share daily-loss calculations, risk limits, reservation ledgers or HALT state. A chart's own `InpAllowDemoTrading` switch and its EA Properties → Allow Algo Trading permission remain chart-specific.

## 7. Execution, confirmation and trailing behaviour

- Each chart needs its own Allow DEMO Trading switch ON, its EA Properties → Allow Algo Trading permission ON, and Broker Costs Reviewed ON for its symbol. MT5 global Algo Trading and broker permission must also permit trading.
- The requested lot must be within the symbol's broker minimum, maximum and step. The EA does not silently round or shrink the requested lot.
- The initial SL is attached with the entry request. The order is rejected or escalated if the resulting position does not show the expected volume and server-side SL. TP is sent as zero.
- A confirmed adverse tick reversal can close this instance's position before its initial SL is reached. The exit reason is logged as `TICK_REVERSAL_CONFIRMED`.
- Reversal-triggered closes remain latched until this instance's flat-history reconciliation releases the matching reservation. An uncertain/partial close is not automatically retried.
- Trailing activates only after the position has moved in profit by the configured activation distance. A BUY SL only moves upward; a SELL SL only moves downward. It never removes or widens an existing stop.
- Trailing remains active for an identified position when this chart's entry switch is OFF or this chart's HALT is active, provided terminal/chart/broker permissions and a fresh quote are available.
- Market Execution may use IOC when FOK is unavailable. IOC can partially fill. A partial/ambiguous fill remains UNKNOWN, latches the current chart's HALT and requires operator reconciliation. No automatic retry or silent volume reduction is performed.
- The current broker's free margin and trade permission are still checked before admission. A different chart's risk policy or HALT is not read as this chart's own control state.

The daily-loss threshold blocks new entries for the affected chart; it does not automatically close its open positions. Monitor positions and the Trade tab. Broker-side stops remain essential. An SL gap or adverse execution can cause loss greater than the percentage threshold.

## 8. DEMO acceptance sequence

After legacy migration is complete and all new chart instances initialize:

1. Keep MT5 global Algo Trading OFF and keep each chart's Allow DEMO Trading OFF.
2. Attach the EA to the first chart. Confirm its unique instance ID, magic numbers, 5% default daily stop and own risk policy are printed.
3. Attach the EA to a second chart. Confirm the instance ID and both magic numbers differ. Its daily-loss limit, risk limits, cost reserve and policy binding are its own.
4. Change one safe chart-local input on the second chart (for example, its daily-loss percentage) while both chart entry switches are OFF. Verify the first chart's policy fingerprint and status do not change.
5. Rebind the changed chart's settings with `InpApplyUpdatedRiskSettings=ON`, global Algo Trading OFF, and no positions/orders/active reservations owned by that chart. Turn the maintenance input OFF and reinitialize it.
6. Confirm each chart reports its own risk policy READY independently.
7. Authorise a DEMO execution test only after account migration and broker evidence are accepted. Start with STR-01 only, then STR-02 only, then both together, on one chart at a time.
8. Verify the correct chart-specific magic number, requested volume, initial broker-side SL and TP=0 for each fill. Verify trailing and reversal close behaviour.
9. Check a HALT or risk-policy mismatch on one chart does not change the other chart's state. Do not artificially trigger dangerous execution tests on a real account.
10. Repeat for each additional symbol/chart. Keep a separate `.set` file and evidence bundle for every chart.

Do not force trades, relax quote/spread gates, widen the initial stop or increase risk just to make the EA trade more often. No signal may simply mean no qualifying tick pattern occurred. Investigate every entry denial using its exact Experts reason.

For each chart, save Inputs, Experts logs, Trade/History evidence, its instance ID and magic numbers, the exact source commit, MT5 build and EX5 SHA-256. Redact account login and personal information before sharing logs.

**Owner DEMO test only.** A successful compile is not proof of profitable execution or LIVE readiness.
