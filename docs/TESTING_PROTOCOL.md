# TickScalper — current testing protocol

**Stage:** controlled owner DEMO algorithmic trading  
**Account:** dedicated Tickmill-Demo hedging account in one terminal  
**Symbols:** exact EURUSD and XAUUSD Market Watch symbols  
**PR:** #19 remains open, draft and unmerged

## 1. Verify the build

Use only the latest successful native MetaEditor build whose manifest source_commit exactly matches the current PR #19 head. Verify the dual EA has 0 errors and 0 warnings and the EX5 SHA-256 matches the manifest. Every source correction supersedes the prior EX5.

CI/source tests do not prove broker fills, runtime risk behaviour or profitability.

## 2. Remove old EA instances

The previous owner log showed an old TickScalper-DualStrategyDemoEA running beside DualStrategyDemoEA, including on an extra XAUUSD H1 chart. Remove the old EA from every chart while flat and after reconciling its positions/orders/reservations. Do not run old and new versions together.

1. Use one Tickmill-Demo hedging account in one terminal.
2. Confirm no open positions, pending orders or unresolved reservations remain.
3. Install the matching DualStrategyDemoEA.ex5 under MQL5/Experts/TickScalper/.
4. Refresh Navigator → Expert Advisors.
5. Attach one instance to EURUSD and one to XAUUSD in the same terminal/account.

## 3. Owner inputs and risk scope

All normal trading controls are editable; listed values are defaults, not hard-coded percentage/lot maxima.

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
| Position-confirmation timeout | 3 sec | Editable; if broker reports DONE but position visibility remains unconfirmed, the intent becomes UNKNOWN/HALT |

The requested lot is accepted exactly or denied; it is never silently resized. Manual and other-EA positions contribute to total/per-symbol risk, margin and account-wide position count. Any pending account order or existing position without measurable protected stop risk blocks new entries.

At the previous saved reference equity of $100, the default 0.25% per-trade allowance was $0.25. The prior log estimated 0.01-lot stop risk at about $3–$4 on XAUUSD and about $0.40 on EURUSD. The EA recalculates from the current requested lot and stop; 0.05 lots still needs a risk and margin budget that can cover its actual stop.

## 4. Shared policy changes

The shared policy binds lot size, cash-risk percentages, margin, position count, combined risk, costs and execution deviation. Margin-use percentage is calculated from saved reference equity. To change shared values:

1. Account flat; no positions, pending orders or active reservations.
2. MT5 global Algo Trading OFF and Allow DEMO Trading OFF on both charts.
3. Enter the same shared values on both charts.
4. On one chart only, turn Apply Updated Risk Settings ON, reinitialise and confirm RISK POLICY APPLIED.
5. Turn the apply checkbox OFF and reinitialise the first chart; then reinitialise the second with identical values and all one-time checkboxes OFF.

Apply preserves saved equity. Reset Risk Reference to Current Equity deliberately changes it and has the same flat-account/master-OFF requirements.

### Daily stop versus emergency HALT

Daily P&L uses the broker-server calendar day, trading deal profit/costs and current floating losses across all account positions. Floating gains do not offset realised losses. An older overnight floating loss can trigger the stop early. The threshold is checked at admission and again immediately before OrderSend; it blocks new entries for the rest of that broker day and is recalculated after rollover. It does not close existing positions or create a persistent HALT.

A persistent HALT is for execution/reconciliation problems. Clear it only after its cause is resolved, the account is flat, no pending orders remain and every reservation is RELEASED. Turn global Algo Trading and both EA master switches OFF; use Clear Persistent Emergency Halt on one chart only, confirm success, turn the checkbox OFF and reinitialise both charts. Never delete Common Files markers manually.

## 5. Broker execution compatibility

At attach, check BROKER SYMBOL PREFLIGHT in each chart's Experts log. Both must report entry_compatible=YES.

- **Request/Instant + FOK:** configured deviation is enforced before submission and checked again against the actual fill.
- **Market + explicit FOK symbol flag:** supported. The broker chooses the fill price, so deviation is not guaranteed before fill. The EA checks the latest quote has not drifted beyond the intent limit before sending, then validates actual fill deviation and stop risk after position visibility.
- **Market without FOK, Exchange or unknown mode:** blocked.

For Market execution, an actual fill outside the deviation or risk allowance becomes UNKNOWN and latches a persistent HALT. The EA does **not** auto-close this uncertain position or manage it as a normal visible position. Its server-side SL/TP remains attached. The owner must manually close it in MT5 or let its server-side SL/TP close it, keep the EA attached for flat-history reconciliation, then clear HALT only after the reservation is RELEASED. Do not clear HALT while the reservation remains active.

The position-confirmation timeout is editable (3 seconds default). If MT5 does not show the position before it expires, the intent becomes UNKNOWN/HALT and is never blindly retried. The 100 ms polling interval is an internal refresh cadence.

## 6. Algorithmic permissions and test sequence

New entries require all of the following:

1. Allow DEMO Trading ON on both charts.
2. Allow Algo Trading checked in both EA properties.
3. MT5 global Algo Trading ON.
4. Broker Costs Reviewed ON after entering a realistic combined commission/swap/fee/slippage reserve.
5. Tickmill-Demo, hedging, FOK compatibility, fresh quote, entry spread, stop, risk, margin and shared-policy checks pass.

Run in this order:
1. STR-01 ON / STR-02 OFF on both charts.
2. STR-01 OFF / STR-02 ON on both charts.
3. Both ON on both charts.

No signal is not a failed order. STR-02 waits for the next newly completed M1 candle after attach/restart. Do not force trades, duplicate orders or blindly retry uncertain outcomes.

## 7. Evidence and stop conditions

Save both Experts logs, both .set files, chart/Inputs screenshots, exact symbols, MT5 build, source commit and EX5 SHA-256. For each trade record order/deal/position IDs, requested/filled lots, prices, SL/TP, costs, slippage, exit reason and final state. Redact account numbers before sharing.

Stop new entries on UNKNOWN, persistent HALT, missing protection, stale quote, ownership mismatch or unreconciled trade. Keep the EA attached while positions or unresolved operations remain. Compile/source tests are not terminal execution evidence.

**Release boundary:** owner DEMO only. LIVE execution, community distribution and profitability claims are not approved.
