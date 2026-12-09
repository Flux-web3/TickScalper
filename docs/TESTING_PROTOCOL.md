# TickScalper — current testing protocol

**Stage:** controlled owner DEMO algorithmic trading  
**Account:** dedicated Tickmill-Demo hedging account in one terminal  
**Symbols:** exact EURUSD and XAUUSD Market Watch symbols  
**PR:** #19 remains open, draft and unmerged

## 1. Verify the build and remove legacy instances

Use only the latest successful native MetaEditor build whose manifest source_commit exactly matches the current PR #19 head. Verify 0 compile errors, 0 warnings and matching EX5 SHA-256. Every source correction supersedes the previous EX5.

The previous owner log showed the old `TickScalper-DualStrategyDemoEA` running beside the newer `DualStrategyDemoEA`, including on an extra XAUUSD H1 chart. Remove all old instances only after their positions/orders/reservations are reconciled. Never mix old and new binaries.

Attach one current EA to EURUSD and one to XAUUSD in the same terminal/account. No old .set files.

## 2. Editable owner controls and account-wide risk

All normal trading controls are editable; these are defaults, not EA-defined lot/risk maxima.

| Control | Default | Scope |
|---|---:|---|
| Requested entry volume | 0.01 lots | Exact request; broker min/max/step apply |
| Risk per trade | 0.25% | Saved equity reference |
| Daily loss stop | 10.00% | Saved equity reference; broker-server day |
| Maximum margin use | 4.00% | Saved equity reference |
| Maximum open positions | 4 | Account positions plus active EA reservations |
| Total open risk | 1.00% | All account positions and active reservations |
| Per-symbol risk | 0.75% | Account-wide, including manual/other-EA positions |
| Per-strategy risk | 0.75% | Attributed through EA reservations |
| Spread / deviation / quote age | 50 / 5 points / 3 sec | Editable |
| Order-intent lifetime | 10 sec | Editable |
| Position-confirmation timeout | 3 sec | Editable; asynchronous, non-blocking polling |
| Management timer | 500 ms | Editable; 100 ms minimum, lower uses more CPU |
| Unconfirmed-submission grace | 60 sec | Editable; minimum 30 sec before history-reviewed recovery |

The requested lot is accepted exactly or denied; it is never silently resized. Manual/other-EA positions contribute to total/per-symbol risk, margin and account-wide position count. Any pending account order or existing position without measurable protected stop risk blocks new entries.

At the prior saved reference equity of $100, the default 0.25% per-trade allowance was $0.25. The prior log estimated 0.01-lot stop risk at about $3–$4 on XAUUSD and about $0.40 on EURUSD. The EA recalculates from the current requested lot and stop; a 0.05-lot request still needs a budget that can cover its actual stop.

## 3. Shared policy changes

The shared policy binds lot size, cash-risk percentages, margin, position count, combined risk, costs and entry deviation. Margin use is calculated against saved equity. To change shared values:

1. Account flat; no positions, pending orders or active reservations.
2. MT5 global Algo Trading OFF and Allow DEMO Trading OFF on both charts.
3. Enter identical shared values on both charts.
4. On one chart only, turn Apply Updated Risk Settings ON, reinitialise and confirm RISK POLICY APPLIED.
5. Turn the apply checkbox OFF and reinitialise the first chart; then reinitialise the second with identical values and all one-time checkboxes OFF.

Apply preserves saved equity. Reset Risk Reference to Current Equity deliberately changes it and has the same flat-account/master-OFF requirements.

## 4. Broker execution compatibility and post-fill checks

At attach, check BROKER SYMBOL PREFLIGHT on both charts. Both must report `entry_compatible=YES`.

- **Request/Instant + FOK:** deviation is checked before submission and after fill.
- **Market + explicit FOK symbol flag:** supported. The broker chooses the fill, so deviation is not guaranteed before execution. The EA checks quote drift before submission, then actual fill deviation and risk after position visibility.
- **Market without FOK, Exchange or unknown mode:** blocked.

Each strategy's fill confirmation is non-blocking and has a separate pending record. The EA polls on incoming ticks and the editable timer. An expired timeout or integrity error becomes UNKNOWN/HALT; no blind retry is made.

The governor verifies actual broker position identity, volume, entry deviation, stop risk, margin, and both server-side SL and TP. If SL/TP mismatch is reported, do not assume the position is protected; inspect it immediately and manually close it if either level is absent or wrong. For other failures, follow the specific reason code. The EA does not auto-liquidate UNKNOWN positions.

Market close requests omit price/deviation (not used for Market Execution). Request/Instant close requests use the current opposite-side quote and configured deviation. All closes still require fresh quote, permissions and FOK. The entry spread ceiling does not block risk-reducing exits.

## 5. Recover an orphaned SUBMITTED/UNKNOWN reservation

If terminal restart/EA removal occurred after SUBMITTED but before a position ID was saved, the durable reservation remains active. When the position manager detects this orphan, it automatically latches the shared account HALT, blocking new entries from both strategies on both charts. Do not delete ledger files or manually remove the reservation.

1. Turn MT5 global Algo Trading OFF and Allow DEMO Trading OFF on both charts.
2. Wait at least the grace period (60 seconds default) after the original request. Review broker positions, working orders and full broker history for the affected symbol and Magic Number.
3. On the affected symbol chart only, enable **Reconcile Unconfirmed Submissions** and reinitialise. This scans both STR-01 and STR-02 Magic Numbers for that symbol.
4. Read each detailed reason. A live position or matching deal causes the EA to bind the position ID and keep the reservation active; manually close or allow verified SL/TP to close it, then wait for FLAT HISTORY RECONCILED.
5. A no-fill reservation is released only when no matching live position/order/deal exists after the grace and the owner confirms history review, or a rejected/cancelled/expired historical order has unchanged remaining volume. Ambiguous or unavailable history stays active.
6. Turn the checkbox OFF and reinitialise. Repeat on the other chart only if it shows an unresolved reservation.

ACTION_COMPLETE means the scan ran, not necessarily that a reservation was released. Read the reason. This action does not clear persistent HALT. After every no-fill reservation has been released and any found position is flat, clear HALT separately using the procedure in Section 6.

## 6. Daily stop versus emergency HALT

Daily P&L uses the broker-server day, trading deal profit/costs and current floating losses across account positions. Floating gains do not offset realised losses; an older overnight floating loss can trigger the stop early. The stop blocks new entries for the remainder of the day and is recalculated after rollover. It does not close existing positions or create a persistent HALT.

Persistent HALT is separate and requires manual resolution. Clear it only after the cause is resolved, the account is flat, no pending orders remain and every reservation is RELEASED. Turn global Algo Trading and both chart master switches OFF; use Clear Persistent Emergency Halt on one chart only, confirm success, turn the checkbox OFF and reinitialise both charts.

## 7. Algorithmic permissions and test sequence

New entries require:
1. Allow DEMO Trading ON on both charts.
2. Allow Algo Trading checked in both EA properties.
3. MT5 global Algo Trading ON.
4. Broker Costs Reviewed ON after entering a realistic combined commission/swap/fee/slippage reserve.
5. Tickmill-Demo, hedging, FOK compatibility, fresh quote, entry spread, stop, risk, margin and shared-policy checks pass.

Run in order: STR-01 alone, STR-02 alone, then both together. No signal is not a failed order. STR-02 waits for the next newly completed M1 candle after attach/restart. Do not force trades, duplicate orders or retry uncertain outcomes.

## 8. Evidence and stop conditions

Save both Experts logs, both .set files, chart/Inputs screenshots, exact symbols, MT5 build, source commit and EX5 SHA-256. For each trade record order/deal/position IDs, requested/filled lots, entry/exit prices, SL/TP, costs, slippage, exit reason and final state. Redact account numbers before sharing.

Stop new entries on UNKNOWN, persistent HALT, missing/incorrect protection, stale quote, ownership mismatch or unreconciled trade. Keep the EA attached while positions or unresolved operations remain. CI tests are not broker-terminal evidence.

**Release boundary:** owner DEMO only. LIVE execution, community distribution and profitability claims are not approved.
