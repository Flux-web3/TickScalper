# TickScalper Dual Strategy DEMO EA — owner guide

## Important

Owner-test revision **0.1.1** is for one dedicated **Tickmill-Demo hedging account** in one MT5 terminal. Never use LIVE or Strategy Tester. PR #19 remains private, draft, open and unmerged.

The previous log showed the old TickScalper-DualStrategyDemoEA and the newer DualStrategyDemoEA running together. Remove every old instance before installing the matching new build. Do not use older EX5 files.

## 1. Install

1. Confirm the Tickmill-Demo server and Retail Hedging account mode.
2. Confirm the account is flat and all old EA orders, positions and reservations are reconciled.
3. Remove the older EA from every chart, including any extra XAUUSD H1 chart.
4. In MT5 choose **File → Open Data Folder → MQL5 → Experts → TickScalper**.
5. Copy the current DualStrategyDemoEA.ex5 there and refresh Navigator → Expert Advisors.
6. Attach one EA to the exact EURUSD symbol and one to the exact XAUUSD symbol. Both must use the same terminal/account.

Use only the latest CI artifact whose manifest source_commit equals the current PR #19 head. Verify 0 compile errors, 0 warnings and the EX5 SHA-256 in the manifest. Every source correction invalidates the previous EX5.

## 2. Inputs

The listed values are defaults, not EA-defined maximums. The lot size, risk percentages, margin percentage, position count, spread, deviation, quote age, order lifetime, position-confirmation timeout and strategy parameters are editable.

| Input | Default | Meaning |
|---|---:|---|
| Allow DEMO Trading | OFF | Main switch for new orders; turn ON only when ready |
| Enable STR-01 / STR-02 | ON / ON | Independently enables each strategy |
| Entry Volume | 0.01 lots | Exact requested lot; 0.01 is not a maximum |
| Risk per Trade | 0.25% | Maximum planned loss for one trade vs saved equity |
| Daily Loss Limit | 10.00% | Blocks new trades for the rest of the broker-server day |
| Maximum Margin Use | 4.00% | Account-wide used/reserved margin vs saved equity |
| Maximum Open Positions | 4 | Account positions plus active EA reservations; manual/other-EA positions count |
| Total Open Risk | 1.00% | Combined stop risk across account positions and reservations |
| Per-Symbol Risk | 0.75% | Combined risk on one symbol, including external positions |
| Per-Strategy Risk | 0.75% | Risk attributed through EA reservations |
| Cost Reserve per Lot | 0.00 | Combined commission, swap, fees and slippage reserve per 1.00 lot |
| Maximum Spread / Deviation | 50 / 5 points | Spread gates entries; deviation is checked before/after fill as mode permits |
| Maximum Quote Age | 3 seconds | Maximum age for entry, exposure and close quotes |
| Order Intent Lifetime | 10 seconds | Maximum age of a prepared entry request |
| Position Confirmation Timeout | 3 seconds | Wait for MT5 to show the broker-confirmed position after DONE |

STR-01 and STR-02 groups expose lookbacks, thresholds, ATR period, cooldowns, stop/target distances, session filter and maximum holding time. The tick-buffer capacity must be at least 32 and at least one greater than STR-01 Lookback Changes. Ratio inputs must remain between 0 and 1; session hours use Tickmill server time.

The broker's actual minimum, maximum and volume step apply. The EA accepts your requested lot exactly or rejects it; it never silently reduces or increases the lot. A 0.05-lot request is possible only when the selected per-trade/combined risk, stop distance, costs and available margin support it.

**Previous log context:** saved reference equity was $100 and default 0.25% per-trade risk allowed $0.25. That log estimated 0.01-lot stop risk around $3–$4 on XAUUSD and about $0.40 on EURUSD. Those were old-run estimates, not fixed broker prices. Changing only the lot to 0.05 will not make an unaffordable order pass.

## 3. Apply changed shared risk settings

The shared account policy binds the lot, cash-risk percentages, margin, position count, combined risk, cost reserve and deviation. Apply changed shared settings only when the account is flat.

1. Confirm no open positions, pending orders or active EA reservations.
2. Turn OFF MT5 global Algo Trading and Allow DEMO Trading on both charts.
3. Enter identical shared values on both charts.
4. On one chart only, turn **Apply Updated Risk Settings** ON and reinitialise.
5. Confirm **RISK POLICY APPLIED** in Toolbox → Experts.
6. Turn the one-time checkbox OFF and reinitialise that chart.
7. Reinitialise the second chart with the same shared values and all one-time checkboxes OFF.

Applying preserves saved equity. **Reset Risk Reference to Current Equity** is separate and deliberately changes the cash-risk baseline. It has the same flat-account/master-OFF requirements.

## 4. Understand execution compatibility

Check **BROKER SYMBOL PREFLIGHT** in each chart's Experts log. Both must report entry_compatible=YES.

- **Request/Instant + FOK:** configured deviation is checked before submission and again after the fill.
- **Market + explicit FOK symbol flag:** supported. The broker chooses the fill price, so the configured deviation is not guaranteed before fill. The EA checks quote drift before sending and validates the actual fill price and stop risk after the position appears.
- **Market without FOK, Exchange or unknown mode:** blocked.

For Market execution, an actual fill outside the deviation or risk allowance becomes UNKNOWN and latches a persistent HALT. The EA does **not** auto-close or continue normal position management for that uncertain fill. Its server-side SL/TP remains attached. Do not treat this state as a normal trade.

If the log reports UNKNOWN/HALT after a fill:
1. Keep the EA attached; do not delete Common Files or reattach an older version.
2. Inspect the position and its server-side SL/TP in MT5.
3. Manually close that position in MT5, or let its server-side SL/TP close it. Do not try another automated order.
4. Wait for the EA to log **FLAT HISTORY RECONCILED**. It releases the reservation only after the position is flat, no matching order remains and position-ID entry/exit volume fully matches.
5. Only after every reservation is RELEASED and the account is flat, turn global Algo Trading and both Allow DEMO Trading switches OFF. On one chart only, turn **Clear Persistent Emergency Halt** ON and reinitialise.
6. Confirm **Emergency halt cleared**, turn that checkbox OFF and reinitialise both charts.

The position-confirmation timeout is editable (3 seconds by default). If MT5 does not show a position before it expires, the intent becomes UNKNOWN/HALT and is never blindly retried. The 100 ms polling interval is an internal refresh cadence.

## 5. Daily stop versus persistent HALT

The daily-loss threshold is based on saved equity and checked against the broker-server calendar day. Closed trade P&L and costs plus current floating losses across all account positions are included; floating gains do not offset realised losses. This means an older overnight floating loss can trigger the daily stop early. Reaching the threshold blocks new entries for the rest of that broker day; it does not close positions or create a persistent HALT.

A persistent HALT is for execution/reconciliation failures. It is not cleared by waiting for a new day. Resolve the position/order/history issue first and release every reservation as described above.

## 6. Enable algorithmic trading

New orders require all of these:

1. Allow DEMO Trading ON in Inputs on both charts.
2. Allow Algo Trading checked in both EA properties.
3. MT5 global Algo Trading ON.
4. Broker Costs Reviewed ON after checking and entering a realistic combined cost reserve.
5. Both symbols pass broker preflight and all quote, spread, stop, risk, margin and shared-policy checks.

There is no manual future start-time setting. Once permissions and safety checks pass, the EA is eligible to trade.

## 7. Run the controlled DEMO sequence

1. **STR-01 alone:** STR-01 ON and STR-02 OFF on both charts.
2. **STR-02 alone:** STR-01 OFF and STR-02 ON on both charts.
3. **Both together:** both ON on both charts.

Observe natural entries, fills, attached SL/TP, Magic Number ownership, exits, costs and history. STR-02 waits for the next newly completed M1 candle after attach/restart. No qualifying signal is recorded as **no signal**, not a failed order. Do not force trades, duplicate orders or retry uncertain outcomes.

Any pending account order, unprotected/unmeasurable position, stale exposure quote or unknown reservation blocks new entries. This is intentional account-wide protection. The entry spread ceiling does not block a close, but closes still require a fresh quote, permissions and FOK.

## 8. Evidence and release boundary

Save both Experts logs, both .set files, chart/Inputs screenshots, exact symbols, MT5 build, date/time, source commit and EX5 SHA-256. For every trade record order/deal/position IDs, requested/filled lots, entry/exit prices, SL/TP, fees, slippage, exit reason and final state. Redact account numbers before sharing.

The ledger is append-only, limited to 50,000 unique intent records and fails closed at capacity. Its FILE_COMMON lock works across MT5 processes on the same host, not separate VPS/machines. Archive/compaction and multi-host coordination are still required before sustained high-volume production.

**Private owner DEMO testing only.** LIVE trading, community distribution and profitability claims are not approved.
