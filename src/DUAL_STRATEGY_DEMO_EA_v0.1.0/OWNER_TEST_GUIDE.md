# TickScalper Independent Chart DEMO EA v1.0.0 — Owner Guide

## 0. Safety boundary and what this release changes

This is a private **Tickmill-Demo retail-hedging** build. Do not attach it to a LIVE account or use MT5 Strategy Tester. It is retail MT5 tick scalping, not exchange-colocated HFT. Strategy thresholds are engineering starting values, not proven profitable settings.

**This release makes every EA chart instance independent.** Each chart gets its own identity, STR-01/STR-02 magic numbers, daily-loss threshold, risk budgets, equity reference, cost reserve, reservation ledger, policy binding and emergency HALT. A HALT, daily-loss stop, or policy change on one chart does not block a different chart instance.

The broker account itself remains one account. MT5's global Algo Trading switch, broker trade permission, actual balance/equity and available/free margin are shared terminal/account facts. The EA performs a final check against the broker's actual free margin; this does not combine chart risk calculations or ledgers.

The EA sends no fixed take-profit. It attaches an initial broker-side SL, can close early on a confirmed adverse tick reversal, and tightens an identified position's SL with server-side trailing. Neither reversal exits nor trailing guarantee a profitable or exact exit price.

Do not install until the PR's native MetaEditor build, regression suite and artifact manifest all pass for the exact source commit. A changed source commit invalidates any older EX5.

## 1. How chart independence works

Every EA attachment is a separate instance. By default, `InpChartInstanceId=AUTO` creates an identity from that chart's MT5 ChartID. The EA derives two unique magic numbers from the identity: one for this chart's STR-01 trades and another for this chart's STR-02 trades. You do not need to set magic numbers manually.

Each instance owns:

- Its Allow DEMO Trading switch and STR-01 / STR-02 switches.
- Requested lot size and per-trade risk.
- Daily PnL calculation and daily-loss threshold.
- Total, symbol and strategy open-risk limits.
- Margin budget and maximum open-position count.
- Broker-cost review switch and cost reserve.
- Saved equity reference and policy binding.
- Reservation ledger, lock, pending-fill reconciliation and cooldowns.
- Persistent emergency HALT / kill switch and maintenance state.

Positions, pending orders, reservations, realised daily PnL and negative floating PnL belonging to another chart's magic numbers are excluded from the current chart's risk calculations.

### Chart Instance ID

Keep `InpChartInstanceId=AUTO` unless you specifically need a manually assigned stable ID. AUTO uses the chart's ChartID, so separate charts get separate identities.

When using an explicit ID, use a unique 3–48 character token containing only letters, numbers, underscore, hyphen or dot. Never put the same explicit ID on two charts. The EA takes an exclusive lease in MT5 `FILE_COMMON`; a duplicate ID on the same Windows host is rejected.

Keep the same explicit ID when replacing the EX5 or reattaching the same logical chart. Changing the ID creates a new independent ledger; it does not inherit the previous chart's reservations or risk history.

The lease coordinates terminals sharing this Windows host's `FILE_COMMON` folder. It is not a distributed lock across different computers or VPSs. When the same broker account is used from multiple computers/VPSs, assign a globally unique explicit instance token to each chart; AUTO is based on ChartID and is not globally unique across terminals. Each host keeps separate ledgers, daily-loss calculations and HALT state, so there is no cross-host combined risk governor. Do not assume files on separate computers coordinate.

## 2. Per-chart risk settings

The following values belong to the chart where you set them. EURUSD and XAUUSD can use different values.

| Input | Default | Meaning |
|---|---:|---|
| `InpInstanceDailyLossLimitPercent` | **5.0%** | Daily realised PnL plus negative floating PnL from this chart's positions |
| `InpRiskPerTradePercent` | 0.25% | Planned initial-stop risk for one trade |
| `InpTotalOpenRiskPercent` | 20% | Combined risk of this chart's own positions and reservations |
| `InpPerSymbolRiskPercent` | 20% | This chart's symbol risk ceiling |
| `InpPerStrategyRiskPercent` | 20% | Separate STR-01 / STR-02 risk ceiling |
| `InpMaxMarginUsePercent` | 30% | This chart's margin budget against its saved equity reference |
| `InpMaxOpenPositions` | 8 | Maximum positions/reservations owned by this chart |
| `InpTradingCostReservePerLot` | 0.0 | Cost reserve used only by this chart |
| `InpBrokerCostsReviewed` | OFF | Turn ON only after reviewing charges for this chart's exact symbol |

The 5% daily-loss stop means this chart stops accepting additional entries when its own daily realised PnL plus negative floating PnL reaches the configured threshold. Another chart can continue under its own threshold, provided MT5 global Algo Trading and the broker still permit trading.

The daily-loss stop is calculated using the broker-server calendar day. It does not count another chart's trades, positions, commissions or floating losses. It blocks **new entries** from this chart; it does not automatically liquidate existing positions. Existing positions remain subject to their own broker-side initial SL, trailing and max-hold logic. The threshold is not a guaranteed maximum loss because gaps, slippage, partial fills and broker execution can exceed it.

**There is no combined account-wide daily-loss cap in this independent mode.** For example, with two charts each set to 5% and each bound to a 100-unit equity reference, each chart independently stops at 5 units of its own measured loss. The account could therefore be down about 10 units before both chart stops have triggered. With three such charts it could be about 15 units. The combined configured stop is the sum of the currency limits saved by all active chart instances; it is not one shared 5% limit. Set each chart's percentage, per-trade risk and total-open-risk limits with the combined exposure in mind.

### Equity reference

Each chart stores its own equity reference when that chart's policy is first established. A new chart uses the account balance snapshot available when its policy is first bound. The saved reference is then specific to that chart instance.

`InpResetRiskReferenceToCurrentEquity` resets only the current chart's reference. Use it only as a one-time maintenance action with this chart's entry switch OFF, MT5 global Algo Trading OFF, and this chart's own positions, pending orders and reservations flat/released.

### Cost inputs

`InpBrokerCostsReviewed` and `InpTradingCostReservePerLot` are per chart. Their values do not need to match another chart. Review the exact symbol Specification and actual commission, swap and fee evidence before marking costs reviewed. Do not enter zero just because a cost is unknown.

## 3. Installing the new EA build

1. Keep MT5 global **Algo Trading OFF**.
2. Confirm that the terminal is logged into **Tickmill-Demo** and the account is in **Retail Hedging** mode.
3. Check the Trade tab and History for open positions, pending orders and previous TickScalper fills.
4. Download the CI artifact for the exact PR/source commit. Extract the outer ZIP, then extract the inner `TickScalper_MT5_build.zip`.
5. From the extracted package use only `DualStrategyEA/DualStrategyDemoEA.ex5`. Keep `OWNER_TEST_GUIDE.md`, `README.md`, `compile-results.json` and `manifest.json`.
6. In MT5 choose **File → Open Data Folder → MQL5 → Experts**. Create `TickScalper` if needed and copy the EX5 into `MQL5/Experts/TickScalper/`.
7. In Navigator → Expert Advisors, right-click and select **Refresh**.
8. Attach one EA instance to each chart you intend to operate. One attachment is one independent instance.
9. Keep each chart's EA input **Allow DEMO Trading** OFF during initial setup.
10. Confirm the Experts tab shows a different `CHART INSTANCE IDENTITY` and different STR-01/STR-02 magic numbers for every different chart. Successful initialization prints `TICKSCALPER INDEPENDENT CHART EA v1.0.0 READY`.

Do not install E0 harnesses, compile probes, the old STR-01 integrated observer, the previous PR #22 fixed-magic build, or archived EX5 files as this EA.

## 4. Configure each chart independently

Open EA Properties → Inputs for each chart. Set the values for that chart only. Do not copy settings automatically from another chart.

| Inputs group | What it controls |
|---|---|
| 01 — Basic Trading | Chart Instance ID; Allow DEMO Trading; STR-01/STR-02 switches; Entry Volume; Risk per Trade |
| 02 — This Chart Risk Limits | Broker Costs Reviewed; Trading Cost Reserve per Lot; Instance Daily Loss Limit %; Max Margin Use %; Max Open Positions; Total / Symbol / Strategy Open Risk % |
| 03 — Tick Feed and Execution | Quote Age; Entry Deviation; Max Spread; intent lifetime; confirmation timeout; management timer; tick buffer and cursor capacity |
| 04 — STR-01 | Lookback; displacement; persistence; velocity; spread; inter-tick gap; feature horizon; cooldown |
| 05 — STR-02 | Lookback; impulse; persistence; velocity; spread; inter-tick gap; pullback min/max; resume amount; setup age; cooldown |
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

These are starting values, not statistically validated parameters. Trade ticks use `SYMBOL_TRADE_TICK_SIZE`, not a pip conversion. Broker stop/freeze levels may require a wider stop. The EA calculates planned risk for the exact requested lot and blocks unsafe requests rather than silently reducing the lot.

Save each chart's Inputs using EA Properties → Inputs → **Save**. Use a distinct `.set` filename for each chart, for example `tickscalper-eurusd-v1.set` and `tickscalper-xauusd-v1.set`. Do not load presets from the old fixed-magic build.

## 5. One-time migration from the previous shared-ledger EA

The previous PR #22 build used fixed magic numbers `8600101` / `8600201` and one account-wide ledger/HALT. The new independent build deliberately refuses to start while it detects an unresolved legacy account-wide HALT, active old reservation, or open/pending order carrying either old magic number.

**Do not leave any PR #22 EA attached and active while the independent build is operating.** Legacy detection is a startup migration guard, not a live cross-version mutex: an old EA that remains running could submit a new fixed-magic trade after a new chart has passed its one-time check. Turn OFF new entries on every old chart. Let old positions be managed to flat under their existing server-side protection or reconcile them safely, verify old orders/positions and durable reservations are resolved, then remove/retire every PR #22 EA before authorising the independent charts. If any old position or uncertain fill remains, stop the rollout; do not delete the legacy ledger or bypass its HALT.

This is intentional. We must not strand an old position by making it invisible to the new per-chart ledger.

### Step A — reconcile legacy reservations, one symbol at a time

1. Keep MT5 global Algo Trading OFF.
2. On the chart for the old EURUSD test symbol, attach the new EA with `InpAllowDemoTrading=OFF` and `InpReconcileLegacyAccountSubmissions=ON`. Keep all other maintenance inputs OFF.
3. Read the Experts log for the old STR-01 and STR-02 results. The migration checks the old magic numbers for the symbol on that chart.
4. Turn `InpReconcileLegacyAccountSubmissions` OFF before continuing.
5. Repeat on the old XAUUSD test symbol.
6. If a reservation remains unresolved or a position/order is present, stop and reconcile broker order/deal history. An absent current position is not proof that an earlier order never filled.

The old account-wide HALT may still block new chart initialization after Step A. That is expected until all old state is reconciled.

### Step B — clear the old account-wide HALT once

Only after the **entire broker account** has no open positions, no pending orders and every old account-wide reservation is RELEASED:

1. Keep MT5 global Algo Trading OFF.
2. On one chart, set `InpAllowDemoTrading=OFF` and `InpClearLegacyAccountHalt=ON`. Keep all other one-time maintenance inputs OFF.
3. Reinitialise the EA. The old governor attempts to clear the legacy HALT only if the old ledger and broker account pass the flat-state checks.
4. Read the Experts result. If the old HALT was not cleared, stop and send the message. Do not delete old `FILE_COMMON` files.
5. Turn `InpClearLegacyAccountHalt` OFF and reinitialise the chart again.

This is the only one-time account-wide transition. After it is complete, every new chart uses a separate `TickScalper\\ChartInstances\\<instance-hash>` namespace with its own HALT and ledger.

### Ordinary maintenance after migration

These controls affect only the current chart instance:

- `InpApplyUpdatedRiskSettings`: rebind this chart's policy while its own positions, orders and reservations are flat/released, with this chart's entry switch OFF and MT5 global Algo Trading OFF.
- `InpResetRiskReferenceToCurrentEquity`: reset only this chart's saved reference; its own positions/orders/reservations must be flat/released.
- `InpClearPersistentEmergencyHalt`: clear only this chart's HALT after its positions/orders and reservations are reconciled.
- `InpReconcileUnconfirmedSubmissions`: reconcile only this chart's STR-01/STR-02 magic numbers.

Only one one-time maintenance input may be enabled per initialization. Turn it OFF and reinitialise the same chart after the action. Do not change another chart's maintenance inputs.

## 6. What remains genuinely shared

Only actual broker/terminal facts remain shared:

- MT5's global Algo Trading toolbar switch. If OFF, no EA chart in that terminal can submit or modify trades.
- Broker/account trading permission and the Tickmill-Demo account.
- Actual broker balance/equity and available/free margin. The EA's final margin check uses the current account's actual free margin.

These facts do not cause charts to share their risk policies, daily-loss calculations, reservation ledgers or HALT state. Each chart has its own Allow DEMO Trading input and its own EA Properties → Allow Algo Trading permission.

## 7. Execution and exit behaviour

- The requested lot must be within the symbol's broker minimum, maximum and volume step. The EA does not silently round or shrink it.
- The initial SL is sent with the entry. If the resulting position does not show expected volume and server-side SL, execution is escalated for reconciliation. TP is sent as zero.
- A confirmed adverse tick reversal can close this chart's position before its initial SL is reached. The exit reason is `TICK_REVERSAL_CONFIRMED`.
- Reversal-triggered closes remain latched until this chart's flat-history reconciliation releases the matching reservation. Uncertain or partial closes are never auto-retried.
- Trailing activates after the configured favourable move. A BUY SL only moves higher; a SELL SL only moves lower. It never removes or widens an existing stop.
- Trailing remains active for an identified position when this chart's entry switch is OFF or its instance HALT is active, provided terminal/chart/broker permissions and a fresh quote are available.
- Market Execution can use IOC when FOK is unavailable. IOC may partially fill. A partial or ambiguous fill remains UNKNOWN and latches this chart's HALT, not another chart's. No automatic retry or silent volume reduction occurs.
- The daily-loss threshold blocks new entries from this chart but does not automatically close its existing positions. The broker-side SL remains essential.

## 8. DEMO acceptance sequence

After legacy migration is complete and all chart instances initialize:

1. Keep MT5 global Algo Trading OFF and keep each chart's Allow DEMO Trading OFF.
2. Attach the EA to the first chart. Confirm its instance ID, magic numbers, daily stop and own risk policy appear in Experts.
3. Attach the EA to a second chart. Confirm its instance ID and both magic numbers differ from the first chart's. Each chart should show its own risk limits and policy state.
4. Change a safe setting on the second chart (for example, daily-loss %) while both chart entry switches are OFF. Confirm that the first chart's policy state does not change.
5. Rebind the changed chart with `InpApplyUpdatedRiskSettings=ON`, global Algo Trading OFF, and no positions/orders/reservations owned by that chart. Turn the maintenance input OFF and reinitialise the same chart.
6. Confirm both chart instances independently report their policy as READY.
7. Authorise a DEMO execution test only after the account migration and broker evidence are accepted. Test STR-01 alone, then STR-02 alone, then both together on one chart at a time.
8. Verify the chart-specific magic number, requested volume, initial server SL and TP=0 for each fill. Verify trailing and reversal-close behaviour.
9. Verify a HALT or risk-policy mismatch on one chart does not change another chart's state. Do not artificially trigger dangerous execution tests on a funded/live account.
10. Repeat for every additional symbol/chart. Keep a separate `.set` file and evidence bundle for every chart.

Do not force trades, relax spread/quote gates, widen initial stops or raise risk just to make the EA trade more often. A lack of signals may simply mean no qualifying tick pattern occurred. Investigate every entry denial using the exact Experts reason.

For each chart, save Inputs, Experts logs, Trade/History evidence, its instance ID and magic numbers, exact source commit, MT5 build and EX5 SHA-256. Redact account login and personal information before sharing logs.

**Owner DEMO testing only.** A successful compile is not proof of profitable execution or LIVE readiness.
