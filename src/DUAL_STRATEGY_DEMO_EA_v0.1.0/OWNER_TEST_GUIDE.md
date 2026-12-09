# TickScalper Dual Strategy DEMO EA — owner guide

## Important

Owner-test revision **0.1.2** is for one dedicated **Tickmill-Demo retail-hedging account** in one MT5 terminal. Never use LIVE or Strategy Tester. This corrected revision is delivered through draft PR #20; PR #19 remains open, draft and unmerged. PR #20 is also draft, open and unmerged.

The previous log showed an old `TickScalper-DualStrategyDemoEA` instance running beside the newer `DualStrategyDemoEA`, including on an extra XAUUSD H1 chart. Remove every old instance before installing the matching new build. Do not run old and new versions together.

## 1. Install

1. Confirm the Tickmill-Demo server and Retail Hedging account mode.
2. Reconcile all positions/orders from older EA instances before removing them.
3. Copy the current `DualStrategyDemoEA.ex5` into `MQL5/Experts/TickScalper/`, replacing the old file.
4. Refresh Navigator → Expert Advisors.
5. Attach one EA to the exact EURUSD symbol and one to the exact XAUUSD symbol. Both use the same terminal/account.

Use only the latest CI artifact produced by PR #20. Confirm the manifest `source_commit` equals the current PR #20 head SHA, and verify all 7 compile targets show 0 errors and 0 warnings. Confirm the EX5 SHA-256 against the manifest. Do not use the earlier PR #19 artifact or any build from a different source commit; every source correction invalidates the previous EX5.

## 2. Inputs

The listed values are defaults, not EA-defined trading maxima.

| Input | Default | Meaning |
|---|---:|---|
| Allow DEMO Trading | OFF | Main switch for new orders |
| Enable STR-01 / STR-02 | ON / ON | Independently enables each strategy |
| Entry Volume | 0.01 lots | Exact requested lot; 0.01 is not a maximum |
| Risk per Trade | 0.25% | Planned loss for one trade vs saved equity |
| Daily Loss Limit | 10.00% | Blocks new entries for the rest of the broker-server day |
| Maximum Margin Use | 4.00% | Account-wide used/reserved margin vs saved equity |
| Maximum Open Positions | 4 | Account positions plus active EA reservations; manual/other-EA positions count |
| Total / Per-Symbol / Per-Strategy Risk | 1.00 / 0.75 / 0.75% | Combined risk budgets |
| Cost Reserve per Lot | 0.00 | Combined commission, swap, fees and slippage reserve per 1.00 lot |
| Maximum Spread / Deviation | 50 / 5 points | Spread gates entries; deviation is checked according to execution mode |
| Maximum Quote Age | 3 seconds | Maximum quote age for entries, exposure and closes |
| Order Intent Lifetime | 10 seconds | Maximum age of a prepared request |
| Position Confirmation Timeout | 3 seconds | Wait after DONE for MT5 to expose the broker position |
| Management Timer Interval | 500 ms | Rechecks strategy/position management and fill confirmation; lower uses more CPU |
| Unconfirmed Submission Grace | 60 seconds | Minimum age before owner may confirm a no-fill reservation |

STR-01 and STR-02 groups expose lookbacks, signal thresholds, ATR period, cooldowns, stop/target distances, session hours and maximum holding times. The tick-buffer capacity must be at least 32 and at least one greater than STR-01 Lookback Changes. Ratio inputs must remain between 0 and 1; session hours use Tickmill server time.

The broker's actual minimum, maximum and volume step apply. The EA accepts your requested lot exactly or rejects it; it never silently reduces or increases the lot. A 0.05-lot request is possible only when selected per-trade/combined risk, stop distance, costs and available margin support it.

**Previous log context:** saved reference equity was $100 and default 0.25% per-trade risk allowed $0.25. That log estimated 0.01-lot stop risk around $3–$4 on XAUUSD and about $0.40 on EURUSD. Those were estimates from that run, not fixed broker prices. Changing only the lot to 0.05 will not make an unaffordable order pass.

## 3. Apply changed shared risk settings

The shared account policy binds the lot, cash-risk percentages, margin, position count, combined risk, cost reserve and entry deviation. Apply changed shared settings only when the account is flat.

1. Confirm no open positions, pending orders or active EA reservations.
2. Turn OFF MT5 global Algo Trading and Allow DEMO Trading on both charts.
3. Enter identical shared values on both charts.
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

After a successful request, confirmation runs without pausing the chart: STR-01 and STR-02 each have a separate pending state, checked on incoming ticks and the management timer. The confirmation timeout is editable (3 seconds default); the actual timeout action is processed on the next tick/timer event.

The EA verifies both actual broker-side SL and TP against the requested levels. **If the log says the server SL/TP does not match, do not assume the position is protected. Inspect the actual position in MT5 and close it manually if either protection level is missing or incorrect.** For other post-fill failures, check the reported reason before assuming which protections were verified.

A Market fill outside allowed deviation/risk, or any post-fill identity/protection mismatch, becomes UNKNOWN and latches a persistent HALT. The EA does **not** automatically liquidate or normally manage that uncertain position. Do not retry it. Keep the EA attached while you reconcile the position and history.

## 5. Recover an unconfirmed submission with no position ID

Use this only when the ledger says **SUBMITTED/UNKNOWN** but no broker position ID was saved, usually after terminal restart or removal during confirmation. When the manager detects this state, it automatically latches the shared account HALT. That blocks both strategies on both charts until reconciliation and a separate HALT-clear action. It is not a force-clear.

1. Turn MT5 global Algo Trading OFF and Allow DEMO Trading OFF on both charts.
2. Wait at least the configured grace period (60 seconds default) after the original request. Review the broker's current positions, active orders and full account history for the affected symbol/Magic Number.
3. On the affected symbol chart only, set **Reconcile Unconfirmed Submissions** ON and reinitialise.
4. Read the detailed STR1 and STR2 reason codes in Toolbox → Experts. The scan checks both strategy Magic Numbers on that chart's symbol.
5. If a live position or deal is found, the EA binds its position ID and keeps the reservation active. Manually close it or let verified server-side protection close it, keep the EA attached, and wait for **FLAT HISTORY RECONCILED**.
6. The reservation is released as a no-fill only when the account has no matching live position/order and the broker history plus your explicit review confirms no fill, or a rejected/cancelled/expired order has unchanged remaining volume. If history is unavailable, partial or ambiguous, the reservation stays active.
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
