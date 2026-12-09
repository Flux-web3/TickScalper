# E1/E2 — shared MT5 execution adapter and account-risk governor

**Document type:** as-built implementation reference  
**Applies to:** private owner-test EA v0.1.1 in PR #19  
**Last reconciled:** 9 December 2026

Read with the [current testing protocol](TESTING_PROTOCOL.md) and [owner guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

## 1. Runtime boundary and broker execution

- Dedicated **Tickmill-Demo** account only; exact server/account identity is checked.
- **Retail hedging** account required. Strategy Tester and LIVE account modes are rejected.
- EURUSD and XAUUSD symbol families only; broker suffixes are retained.
- Request/Instant entries require FOK and use the configured deviation before submission.
- Market entries are supported only when the symbol advertises the explicit FOK flag. Market requests set price/deviation to zero because the broker selects the fill price; the configured deviation is then checked against the actual fill.
- Market-without-FOK, Exchange and unknown execution modes are rejected. Each chart prints BROKER SYMBOL PREFLIGHT; both must report entry_compatible=YES.
- The private build bypasses login allowlist/local licence only in this EA. Tickmill-Demo, hedging, symbol, permissions, risk, ledger and server-side protection checks remain enforced.

## 2. Editable policy and exact lot sizing

| Input | Default | Basis |
|---|---:|---|
| Requested lot size | 0.01 | Exact volume; broker minimum, maximum and step apply |
| Risk per trade | 0.25% | Saved equity reference |
| Daily loss stop | 10.00% | Saved equity reference |
| Maximum margin use | 4.00% | Saved equity reference |
| Maximum open positions | 4 | Account-wide positions plus active reservations |
| Total open risk | 1.00% | Account-wide, saved equity reference |
| Per-symbol risk | 0.75% | Account-wide, saved equity reference |
| Per-strategy risk | 0.75% | Attributed via reservations |
| Spread / deviation / quote age | 50 / 5 points / 3 seconds | Editable |
| Order-intent lifetime | 10 seconds | Editable |
| Position-confirmation timeout | 3 seconds | Editable; wait for broker position visibility after DONE |

These are defaults, not code-level maxima. The lot input has no EA-specific 0.01 ceiling. The governor accepts the exact requested lot or denies it; it does not silently round down, reduce, increase or resize. It checks broker volume rules, stop loss in account currency, configured costs and per-trade, total, symbol, strategy and margin budgets.

The saved equity reference persists across restarts. Applying changed policy preserves it; resetting it is a separate one-time action. Margin use is checked against saved reference equity in both admission and post-fill validation. Broker free margin and OrderCheck remain separate constraints.

## 3. Account exposure

The governor is account-wide:
- All visible account positions contribute to total/per-symbol risk, used margin and the position count, including manual/other-EA positions.
- Active durable reservations not yet represented by visible positions also contribute. A matching live position and reservation are counted once.
- Per-strategy risk is attributed through the EA reservation ledger.
- Any pending account order blocks new entries because pending-order sizing/remainder handling is not implemented.
- Positions without a usable server-side SL or a fresh quote cannot be measured and block new entries.
- Only one active reservation is allowed per strategy/symbol. STR-01 and STR-02 may each own a separate position on a symbol because the account is hedging.

These are intentional fail-closed exposure checks, not hidden lot or percentage maxima.

## 4. Daily loss and persistent emergency halt

Daily net P&L uses the broker-server calendar day: closed-deal profit, commission, swap and fees, plus current floating losses across account positions. Deposits/credits are excluded, and floating gains do not offset realised losses. Because all current floating losses are counted, an older overnight loss can trigger the daily stop early.

The threshold is checked at admission and again immediately before OrderSend. It blocks new entries for the remainder of that broker day and is recalculated after rollover. It does not close existing positions or create a persistent HALT. If the threshold is crossed only after an accepted order, post-fill identity/protection/risk checks still reconcile the position; the next entry is blocked.

A persistent HALT is reserved for execution/reconciliation failures such as uncertain fills or identity, stop, deviation, risk, margin or exposure mismatches. It does not auto-liquidate positions.

## 5. Durable ledger and locking

- Risk reservations are flushed before order submission. Ledger states include reservation, submission, unknown, visible, closing and release.
- The exclusive FILE_COMMON lock retries only transient error 5004 briefly. It coordinates MT5 processes on the **same host**, not separate computers/VPS hosts.
- The append-only ledger has a 50,000 unique-intent technical capacity and fails closed at capacity. Tested archive/rotation is required before sustained high-volume production.
- Uncertain/partial outcomes retain their reservation and are never blindly retried.

## 6. Entry, fill and close lifecycle

1. Strategy code emits a versioned intent; it does not call OrderSend.
2. E2 checks account identity/policy, daily stop, exact volume, stop risk, costs and account exposure/margin.
3. A durable reservation is committed under the lock.
4. E1 rechecks quote age, source-intent drift, entry spread, execution mode/FOK, volume and stop constraints.
5. The daily stop is checked again. If pre-send validation fails, an unused reservation is released only after confirming no matching position/order exists. OrderCheck must pass; SUBMITTED is persisted; OrderSend is called once.
6. API acceptance is not a confirmed fill. The adapter verifies symbol, Magic Number, side, volume, stable position ID, SL/TP and actual fill price.
7. A fill is checked for post-fill deviation, stop risk, account risk and margin. A mismatch leaves UNKNOWN and persistent HALT for manual reconciliation.
8. Position visibility is checked for the editable timeout (3 seconds by default). Expiry creates UNKNOWN/HALT; no automatic retry is made.
9. A close is risk-reducing: the entry spread ceiling is not applied, but fresh quote, permissions and FOK are still required. A close is sent once; uncertain outcomes remain CLOSING/UNKNOWN.
10. Reservation release requires a flat position, no matching order and position-ID history proving opposite-direction exits with equal total entry/exit volume.

Flat-history release accepts SL, TP, stop-out, EA closes with matching Magic Number and fully reconciled manual terminal/mobile/web closes. It rejects reversals, close-by, mismatched position IDs/symbol/direction, missing history and incomplete volume.

**Market post-fill exception:** if actual fill deviation or risk breaches the approved limit, the EA does not auto-close the UNKNOWN position or manage it as a normal visible position. Broker-side SL/TP remains attached. The owner must manually close it or let the server-side stop close it, keep the EA attached for flat-history verification, then clear HALT only after every reservation is RELEASED.

## 7. Known constraints

- Pending orders and unprotected/unmeasurable external positions block all new entries.
- FOK is required to avoid ambiguous partial-fill/working-remainder states.
- A persistent HALT does not liquidate positions.
- The 50,000-record ledger needs tested compaction/archive before sustained high-volume production.
- FILE_COMMON locking does not coordinate separate physical hosts.
- Correlation/FX-factor portfolio concentration, peak-to-trough equity drawdown, pending-order risk modelling, IOC/RETURN partial-fill management and automated HALT liquidation are not implemented.
- Position management runs on a one-second timer. Server-side SL/TP is the protection; time/reversal exits may be processed on the next timer event.
- CI compilation/source tests do not prove Tickmill terminal fills, actual slippage, close behaviour or profitability.

**Release boundary:** private controlled DEMO testing only. LIVE execution, community distribution and profitability claims are not approved.
