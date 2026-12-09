# TickScalper Dual Strategy DEMO EA — owner guide

## Important

Owner-test revision **0.1.4** is for one dedicated **Tickmill-Demo retail-hedging account** in one MT5 terminal. Never use LIVE or Strategy Tester. This corrected revision is delivered through draft PR #20; PR #19 remains open, draft and unmerged. PR #20 is also draft, open and unmerged.

The previous log showed an old `TickScalper-DualStrategyDemoEA` instance running beside the newer `DualStrategyDemoEA`, including on an extra XAUUSD H1 chart. Remove every old instance before installing the matching new build. Do not run old and new versions together.

## 1. Install

1. Confirm the Tickmill-Demo server and Retail Hedging account mode.
2. Reconcile all positions/orders from older EA instances before removing them.
3. Copy the current `DualStrategyDemoEA.ex5` into `MQL5/Experts/TickScalper/`, replacing the old file.
4. Refresh Navigator → Expert Advisors.
5. Attach one EA to the exact EURUSD symbol and one to the exact XAUUSD symbol. Both use the same terminal/account.
6. The EA evaluates entry requests only when a fresh tick arrives for that chart's symbol. The 500 ms timer still updates STR-02, refreshes policy and manages existing positions; it does not submit new entries from a cached quote.

Use only the latest CI artifact produced by PR #20. Confirm the manifest `source_commit` equals the current PR #20 head SHA, and verify all 7 compile targets show 0 errors and 0 warnings. Confirm the EX5 SHA-256 against the manifest. Do not use the earlier PR #19 artifact or any build from a different source commit; every source correction invalidates the previous EX5.

## 2. Inputs

The Inputs tab has been simplified. You only need the basic trading controls, the separate broker-cost review and one-time maintenance actions.

| Group | Setting | Default | Meaning |
|---|---|---:|---|
| Basic Trading | Allow DEMO Trading | OFF | Main switch for opening new trades |
| Basic Trading | Enable STR-01 / STR-02 | ON / ON | Turn either strategy on or off |
| Basic Trading | Entry Volume | 0.01 lots | Exact lot requested for each trade; not a maximum |
| Basic Trading | Risk per Trade | 0.25% | Maximum planned loss for one trade versus saved equity |
| Basic Trading | Daily Loss Limit | 10.00% | Blocks new entries for the rest of the broker-server day |
| Broker Cost Review | Broker Costs Reviewed | OFF | Turn ON only after confirming actual account costs |
| Broker Cost Review | Cost Reserve per Lot | 0.00 | Extra cost allowance per 1.00 lot in account currency |
| Maintenance | Apply Updated Risk Settings | OFF | One-time apply; normally leave OFF |
| Maintenance | Reset Risk Reference to Current Equity | OFF | Separate equity-baseline reset; normally leave OFF |
| Maintenance | Clear Persistent Emergency Halt | OFF | Use only after all positions, orders and reservations are reconciled |
| Maintenance | Reconcile Unconfirmed Submissions | OFF | Recover an abandoned reservation or uncertain order after checking history |

**Everything else is preset internally.** You do not need to edit margin ceiling, position cap, combined risk limits, spread/deviation limits, quote age, timers, ATR, strategy thresholds, session hours, cooldowns or holding times.

The internal presets retain the values from your latest owner log: 30% margin ceiling, 8 account positions, 20% total/per-symbol/per-strategy risk, 5-point deviation, 50-point spread ceiling, 3-second quote age, 10-second intent lifetime, 5-second position confirmation and 500 ms management timer.

The exact lot you request is accepted or rejected; the EA never silently resizes it.

**Quote freshness:** a new entry is checked only on an incoming chart-symbol tick. The 3-second age check remains mandatory. `ENTRY_QUOTE_UNAVAILABLE` means MT5 could not fetch a quote; `ENTRY_QUOTE_INVALID` means bid/ask or timestamp was invalid; `ENTRY_QUOTE_CLOCK_SKEW` means the quote timestamp is ahead of broker time; `ENTRY_QUOTE_STALE` includes the actual age and allowed age. A stale quote blocks that entry rather than weakening protection.
 A 0.05-lot request is possible only when the stop risk, cost reserve, available margin and combined account-risk budgets allow it.

**Use the same Entry Volume, Risk per Trade, Daily Loss Limit, Broker Costs Reviewed and Cost Reserve on both EURUSD and XAUUSD charts.** Your latest log showed EURUSD requesting 0.03 lots and XAUUSD requesting 0.01 lots. Those shared values must match because both charts use one account policy. Choose the lot you actually intend to request and enter the same value on both charts.

The saved equity reference is currently $100 in your log. The per-trade percentage is still editable. Keep it at the level you deliberately selected; increasing it just to make a larger lot pass would increase the allowed loss rather than solve the lot-size affordability problem.

## 3. Apply changed shared risk settings

The shared account policy binds the basic lot/risk settings, broker-cost reserve and internal presets. Apply changes only when the account is flat, there are no pending orders and all reservations are RELEASED.

1. Confirm no open positions, pending orders or active EA reservations.
2. Turn OFF MT5 global Algo Trading and Allow DEMO Trading on both charts.
3. Enter identical Entry Volume, Risk per Trade, Daily Loss Limit, Broker Costs Reviewed and Cost Reserve values on both charts.
4. On one chart only, turn **Apply Updated Risk Settings** ON and reinitialise.
5. Confirm **RISK POLICY APPLIED** in Toolbox → Experts.
6. Turn the apply checkbox OFF and reinitialise the first chart.
7. Reinitialise the second chart with the same shared values and all one-time checkboxes OFF.

Apply preserves saved equity. **Reset Risk Reference to Current Equity** is separate and deliberately changes the cash-risk baseline. It has the same flat-account/master-OFF requirements.

## 4. Broker execution compatibility

Check **BROKER SYMBOL PREFLIGHT** in each chart's Experts log. Both must report `entry_compatible=YES`.

- **Request/Instant + FOK:** configured deviation is checked before submission and again after fill.
- **Market + explicit FOK symbol flag:** supported and preferred. Market fill deviation is checked after the fill, not guaranteed before it.
- **Market + IOC only:** supported when `SYMBOL_FILLING_IOC` is advertised. IOC may partially execute. A partial entry or close becomes UNKNOWN, shared HALT is latched, and automatic retry/remainder execution is disabled. Inspect the actual position, broker history and server-side SL/TP before manual reconciliation.
- **Market with neither FOK nor IOC, Exchange or unknown mode:** blocked. Both charts must report `entry_compatible=YES` and show the selected fill mode.

After a successful request, confirmation runs without pausing the chart: STR-01 and STR-02 each have a separate pending state, checked on incoming ticks and the management timer. The confirmation timeout is an internal 5-second preset; the timeout action is processed on the next tick/timer event.

The EA verifies both actual broker-side SL and TP against the requested levels. **If the log says the server SL/TP does not match, do not assume the position is protected. Inspect the actual position in MT5 and close it manually if either protection level is missing or incorrect.** For other post-fill failures, check the reported reason before assuming which protections were verified.

A Market fill outside allowed deviation/risk, or any post-fill identity/protection mismatch, becomes UNKNOWN and latches a persistent HALT. The EA does **not** automatically liquidate or normally manage that uncertain position. Do not retry it. Keep the EA attached while you reconcile the position and history.

## 5. Recover an unconfirmed submission with no position ID

Use this when the ledger contains an abandoned **RESERVED** intent that never reached OrderSend, or a **SUBMITTED/UNKNOWN** order with no saved broker position ID. Version 0.1.2 wrote datetime as display text while its reader expected an integer timestamp. Version 0.1.3 reads both the old display format and new epoch timestamps, and writes new rows in epoch format. Do not delete, rename or manually edit the shared ledger. When an orphaned SUBMITTED/UNKNOWN state is detected, the manager automatically latches the shared account HALT. That blocks both strategies on both charts until reconciliation and a separate HALT-clear action. It is not a force-clear.

1. Turn MT5 global Algo Trading OFF and Allow DEMO Trading OFF on both charts.
2. Wait at least the configured grace period (60 seconds default) after the original request. Review the broker's current positions, active orders and full account history for the affected symbol/Magic Number.
3. On the affected symbol chart only, set **Reconcile Unconfirmed Submissions** ON and reinitialise.
4. Read the detailed STR1 and STR2 reason codes in Toolbox → Experts. The scan checks both strategy Magic Numbers on that chart's symbol. A stale RESERVED row is released only after the scan verifies no matching live position, active order, deal or historical order after its creation. Any broker evidence leaves it reserved for manual review.
5. If a live position or deal is found, the EA binds its position ID and keeps the reservation active. Manually close it or let verified server-side protection close it, keep the EA attached, and wait for **FLAT HISTORY RECONCILED**.
6. A RESERVED row is released only when the account has no matching position/order and no broker deal or historical order evidence after its creation. A SUBMITTED/UNKNOWN row is released only after no-fill history is proven, or a rejected/cancelled/expired order has unchanged remaining volume. Any evidence, partial fill, unavailable history or ambiguity keeps the reservation active.
7. Turn **Reconcile Unconfirmed Submissions** OFF and reinitialise. Repeat on the other symbol chart only if its own log shows an unresolved reservation.

The success text **ACTION_COMPLETE** means the recovery scan ran; it does not always mean the reservation was released. Read the detailed reason. The scan does not clear persistent HALT. After a no-fill reservation is released, clear the account HALT separately using the flat-account procedure below.

## 6. Daily stop versus persistent HALT

The daily P&L window uses the broker-server day and includes closed trading P&L/costs plus current floating losses across the account. Floating gains do not offset realised losses, so an older overnight loss can trigger the daily stop early. Reaching the threshold blocks new entries for the rest of that broker day; it does not close existing positions or create a persistent HALT.

A persistent HALT is for serious execution/reconciliation defects, including an orphaned SUBMITTED/UNKNOWN reservation or partial IOC execution. It blocks new entries for both strategies. Clear it only after the cause is resolved, the account is flat, no orders remain and every reservation is RELEASED.

To clear it safely:
1. Inspect both symbols' positions, active orders and history. Reconcile every unknown/partial submission and close lifecycle; never force-clear an unresolved position or reservation.
2. Turn OFF **Allow DEMO Trading** in the EA **Inputs** on both charts.
3. Turn OFF the separate **MT5 main-toolbar Algo Trading** button. The chart's EA Properties **Allow Algo Trading** checkbox is a third permission; changing only that checkbox will not satisfy the halt-clear guard.
4. With the account flat, no pending orders and all reservations RELEASED, set **Clear Persistent Emergency Halt** ON on one chart only and reinitialise that chart.
5. Read the exact `EMERGENCY HALT MAINTENANCE` result. If it reports active positions/orders/reservations, stop and resolve them; do not force-clear.
6. Turn **Clear Persistent Emergency Halt** OFF and reinitialise both charts. Keep global Algo Trading OFF until both charts reload cleanly and the shared HALT is no longer reported.


## 7. Enable and test

New orders require Allow DEMO Trading ON on both charts, Allow Algo Trading checked in both EA properties, MT5 global Algo Trading ON, Broker Costs Reviewed ON after actual costs are entered, and all quote/stop/risk/margin/policy checks passing.

Test in this order: STR-01 alone, STR-02 alone, then both together on EURUSD and XAUUSD. No signal is not a failed order. STR-02 waits for the next completed M1 candle after attach/restart. Do not force trades, duplicate orders or retry uncertain outcomes.

Pending account orders and unprotected/unmeasurable external positions block new entries. This is intentional account-wide protection. A close is not blocked by the entry spread ceiling, but still needs a fresh quote and permissions. It uses broker-supported FOK-preferred/IOC-fallback mode. Partial IOC closes lock the reservation, raise shared HALT and are never auto-retried.

## 8. Evidence and release boundary

Save both Experts logs, both .set files, chart/Inputs screenshots, exact symbols, MT5 build, date/time, source commit and EX5 SHA-256. For every trade record order/deal/position IDs, requested/filled lots, entry/exit prices, SL/TP, fees, slippage, exit reason and final state. Redact account numbers before sharing.

The ledger grows dynamically with no fixed intent-count cutoff. It fails closed on memory-allocation, file-read/write or corruption errors; replaying a very large append-only history can still increase RAM use and processing time. Archival/compaction is not implemented. Its FILE_COMMON lock coordinates MT5 instances on the same host, not separate VPS/machines.

**Private owner DEMO testing only.** LIVE trading, community distribution and profitability claims are not approved.
