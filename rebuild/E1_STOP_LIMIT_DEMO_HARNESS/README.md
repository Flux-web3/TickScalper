# TickScalper E1 Stop-Limit DEMO harness

**Build status:** source implementation added; CI is being rerun after correcting the MetaEditor version warning and tightening the account/operator guards.  
**Current runtime mode:** OBSERVATION ONLY. A hard source-level constant disables submission, cancellation and reconciliation in this build.  
**Broker scope:** exact Tickmill Ltd / Tickmill-Demo / USD / DEMO identity only.  
**Strategy scope:** no STR-01/STR-02 integration, no signal generation and no production-EA changes.

## 1. Purpose

This is a separate MetaTrader 5 Expert Advisor intended to become the manually operated Tickmill DEMO harness for the E1 Stop-Limit lifecycle. It is not a production trading EA and it is not connected to strategy code.

The current build is deliberately incapable of sending or removing an order. It validates the harness source and compiles it natively, but the constant `STR1_E1_DEMO_BROKER_ACTIONS_ENABLED` is `false`. Setting ordinary EA inputs cannot override this source-level gate.

Do not install it as a trading EA or treat its compile as broker-execution approval.

## 2. Exact account and chart pinning

At runtime, the harness refuses to initialise unless all checks pass:

- Account trade mode is DEMO.
- Broker company is exactly `Tickmill Ltd`.
- Server is exactly `Tickmill-Demo`.
- Account currency is exactly `USD`.
- Account margin mode is `RETAIL_HEDGING`, matching the approved Tickmill DEMO account configuration.
- Account login equals the mandatory `InpExpectedAccountLogin` input. Zero is invalid.
- The terminal is connected and not in Strategy Tester.
- The chart symbol exactly matches `InpSymbol`.
- Symbol begins with EURUSD or XAUUSD, including a broker suffix if one exists.
- A valid `InpHarnessInstanceId` is supplied.

The login value is intentionally not guessed or embedded. It must be read from the owner's Tickmill DEMO terminal.

## 3. Current build behaviour

The default action is `OBSERVE_ONLY`. The EA:

1. Validates the exact account and chart pin.
2. Initialises the existing account-scoped risk governor and pending-order journal.
3. Reads and logs the pending-journal row count and schema.
4. Logs account identity and balance/equity/margin metadata. The raw account login is not written to the Experts log.
5. Starts a bounded timer (2–30 seconds).
6. Keeps `OnTick` empty; it has no signal engine.
7. Does not call `OrderCheck`, `OrderSend`, `OrderSendAsync`, order removal, position modification or position close.
8. Does not rebind or clear any risk policy or HALT state.

In this build, the periodic reconciliation call is also blocked by the source-level broker-action gate. The timer itself is compiled so the future approved build can call `ReconcileAll` on a controlled schedule.

## 4. Policy binding protection

The account risk governor stores an account policy fingerprint in the shared MT5 `FILE_COMMON` directory. The fingerprint includes all risk policy fields, account identity and policy ID.

The harness duplicates the governor's deterministic account-key and policy-fingerprint calculation and requires the existing `STR1POLICY1` binding file to match exactly before any future submission, cancel or reconciliation path can be entered.

It refuses both:
- a missing policy binding (automatic first-bind is forbidden); and
- a different policy fingerprint (automatic rebind is forbidden).

This is important because the account binding file stores the fingerprint, not a reconstructable copy of all policy settings. The owner must provide the exact previously approved values. Do not guess or loosen them to make the harness run.

The risk-policy input defaults are all fail-closed. `InpRiskMasterEnabled` defaults to false. The account-level governor remains responsible for enforcing the persistent kill switch, reservations, risk, margin and daily-loss controls. The harness never calls a HALT clear or policy rebind method.

The existing separate v1.1.5 XAUUSD HALT must remain untouched. If the shared account kill switch is active, the governor will deny new risk admission. The harness will not attempt to clear it.

## 5. Future operator inputs

The future explicitly approved DEMO build will require:

- Exact account login and a unique harness instance ID.
- Exact Market Watch chart symbol.
- A dedicated magic number unused by another EA.
- One side, requested lot size, trigger, protected limit, SL and optional TP.
- Maximum account-currency risk and maximum permitted spread.
- Five-minute pending expiry (300 seconds).
- The exact existing risk-policy ID and every original policy field.
- Manual arm input plus a separate exact confirmation phrase, followed by a native MT5 YES/NO confirmation dialog that displays the exact instrument, side, size, trigger, protected limit and stop.
- For cancellation, the durable intent ID must resolve to a pending record owned by this harness instance with the same configured strategy ID, chart symbol and dedicated magic number. The dialog displays the durable intent ID, order ticket, symbol, side and volume; a separate confirmation phrase and YES/NO confirmation are required.
- The cancellation path reconciles only that named intent, not every account journal record. It sends at most one cancel request for a verified working/activated order or a verified partial-fill remainder. It does not close or modify any position.

The risk policy is not a new test policy. It must match the already bound account policy fingerprint. The account must be flat and have no active orders before a first controlled submission.

The future action dispatch is one-shot on EA initialisation only. Before submission or cancellation can reach the core adapter, the operator must pass the input arm and exact phrase checks and then explicitly select YES in the native MT5 confirmation dialog. Selecting NO aborts before risk reservation (submit) or before reconciliation/cancel (cancel). There is no OnTick submission loop. The future periodic reconciler will inspect the durable ticket, broker active/history books, deals and live position and can issue the one-shot remainder-cancel safety action after a partial fill. Ambiguous results retain reservations and latch the persistent HALT.

## 6. Activation is a separate approval gate

The source constant is deliberately false in this build. A future code revision may set it true only after the owner explicitly approves one DEMO broker lifecycle test and confirms the exact account/risk-policy inputs.

Even in that later build, a broker action additionally requires:
- `InpArmManualAction=true`;
- the matching explicit operator confirmation phrase;
- exact account/server/symbol checks;
- current trading permissions;
- successful preflight and the existing E2 risk admission;
- an existing exact account policy binding; and
- an empty account for the first manual submission.

Do not change the source constant yourself or compile a modified copy. Use only the reviewed build supplied after the separate approval.

## 7. Required broker-side acceptance after authorisation

The later test must record the Experts, Trade and History tabs and prove:

1. Exactly one pending Stop-Limit order was placed, with one durable broker ticket.
2. Buy and Sell trigger/limit geometry is respected.
3. Stop-Limit activation changes to the corresponding Limit type on the same ticket.
4. Full fill, exact deal aggregation and position identity reconcile.
5. Partial fill preserves the full reservation, latches HALT and handles the unfilled remainder with at most one cancel request.
6. Cancel acknowledgement is not treated as terminal cancellation.
7. Five-minute expiry and no-fill risk release are confirmed by terminal broker history.
8. The filled position has the expected server-side SL/TP and does not breach the protected limit.
9. Restart/crash recovery restores the same order ticket and never sends a duplicate.
10. Exit deals reconcile to the stable position identifier and the position is absent before reservation release.
11. HALT persists across terminal restart and cannot be cleared while any reservation, position or order remains.

An accepted `OrderCheck`, passing source tests or a native EX5 compile does not satisfy these broker-side checks.

## 8. Current deployment instruction

**Do not install or run this source-gated build for trading.** The current artifact is a compile/test deliverable only. Keep the original terminal Algo Trading setting unchanged, keep the separate XAUUSD HALT in place, and do not attach the EA to any production chart.

The next deliverable after CI is a reviewed observation-only compile package and a separate authorization request for the first DEMO order lifecycle test. No LIVE trading is authorised.
