# E0 — Owner's first Tickmill DEMO test

**Obsolete. Do not run this test.** E0 is retired and cannot send orders since version 1.001. The current tests are in `../E1_STOP_LIMIT_LIFECYCLE/OWNER_MT5_REQUIRED_TESTS.md`. Kept as history.

**Purpose:** verify one broker order from submission through a broker-confirmed fill, server-side protection and broker-history-confirmed closure. This is not a strategy or profitability test.

## Before attaching the EA

Do not use the old v1.1.5 EA. Do not run E0 on more than one chart. The first test is one EURUSD-family chart only, on the exact Tickmill DEMO server.

From MT5, copy the exact values for:
- Account company
- Account server
- Account currency (the current default expects `USD`)
- Chart symbol, including any suffix

Read the symbol specification and confirm:
- Point, digits and trade tick size
- Minimum stop distance
- Minimum, maximum and step for volume
- Current execution and supported filling modes
- Trading permission and session status

Confirm the round-turn commission and fees for the symbol. The default cost reserve is 6 account-currency units per 1.00 lot; do not mark costs reviewed unless that amount is conservative for the account and instrument.

## Inputs

Keep the safety defaults unless the broker's symbol specification requires a stricter value:

| Input | First-test setting |
|---|---|
| Manual DEMO orders | OFF until every other input is reviewed; then the owner may enable it |
| Expected company / server / currency / symbol | Exact MT5 values; never guess |
| Test volume | 0.01; no automatic resizing |
| Stop-loss points | Must be a positive value and at least the broker's minimum; calculate using the symbol's point/tick specification |
| Maximum spread | 30 points by default; do not widen simply to make a request pass |
| Maximum margin | 30% of current balance; hard-capped in code |
| Risk per trade | 2% maximum of current balance; hard-capped in code |
| Costs reviewed | Enable only after verifying commission/fees |
| Cost reserve | 6 per lot in the account currency, unless a higher conservative reserve is justified |
| Adverse fill deviation | 5 points; equality passes, any amount above the limit halts |

The current E0 probe uses current account balance for its one-trade 2% risk check. It does not use the old v1.1.5 starting-equity baseline. The separate 10% daily-loss and 20% lifetime-loss controls are not implemented in E0; they remain a later governor gate.

## Controlled order sequence

1. Attach E0 only to the pinned EURUSD-family DEMO chart with global Algo Trading still OFF. Confirm the panel says manual orders are OFF and no order has been sent.
2. Review every input. Only then set `InpEnableManualDemoOrders=true`, enable the EA's Allow Algo Trading permission and enable terminal Algo Trading.
3. Click exactly one of the E0 DEMO BUY / SELL buttons once. Do not click both. E0 is one-shot and never retries.
4. Confirm the Experts log shows preflight and OrderCheck results. A send acknowledgement, `TRADE_RETCODE_DONE`, or an order ticket is **not** proof of a fill.
5. In Toolbox → Trade, locate the actual position. Confirm symbol, side, volume and the server-side SL. The EA only records `POSITION_PROTECTED` after reading the live MT5 position and non-zero SL.
6. After recording the open position and server-side SL evidence, manually close the DEMO position from MT5. E0 has no automatic close, trailing stop, reversal exit or max-hold management.
7. In Toolbox → History, confirm the actual entry and exit deals, deal tickets, prices, volumes, commission/fees and realised result. Confirm there is no remaining position or pending order.
8. Confirm the event journal reaches `CLOSED_CONFIRMED` and that the MT5 Trade/History tabs and Experts log agree.

## Stop conditions

If the panel or journal reports `UNKNOWN_HALTED`, a partial fill, missing SL, deviation breach, risk breach, a journal error, a missing position without exit history, or contradictory history:

- Do not place another order.
- Do not change the magic number to bypass the one-shot lock.
- Do not delete terminal global variables, clear locks, restart to get another attempt, or reinstall v1.1.5.
- Inspect the actual MT5 Trade and History tabs. If an open position has no correct server-side SL, protect or close it manually in MT5.
- Preserve the Experts log and `MQL5/Files/Common/TickScalper_E0/events.csv` for diagnosis.

A preflight block before submission is different from an unknown broker outcome: it creates no order and does not consume the one-shot lock. A request that reached `OrderSend` consumes the one-shot lock even if the outcome is uncertain.

## What counts as PASS

All four evidence sources must agree: the E0 event journal, MT5 Experts log, MT5 Trade tab during the open position, and MT5 History tab after closure. The broker's actual deal tickets and volumes must reconcile, the live position must have had a server-side SL, and the account must be flat afterward.

A source-policy pass, Python test pass or native compile pass does not count as a DEMO runtime pass. A single DEMO execution does not prove strategy profitability or live-market execution quality.
