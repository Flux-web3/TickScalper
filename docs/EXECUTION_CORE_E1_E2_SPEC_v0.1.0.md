# E1/E2 — shared MT5 execution adapter and account-risk governor

**Document type:** as-built implementation reference  
**Applies to:** private owner-test EA v0.1.1 in PR #19  
**Last reconciled:** 9 December 2026

Read with the [current testing protocol](TESTING_PROTOCOL.md) and [owner guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

## 1. Runtime and broker execution

- Dedicated **Tickmill-Demo** account only; exact server/account identity is checked.
- **Retail hedging** required. Strategy Tester and LIVE are rejected.
- EURUSD and XAUUSD symbol families only; broker suffixes are retained.
- Request/Instant entries use FOK and enforce the configured deviation before submission.
- Market entries are supported only when the symbol advertises explicit FOK. The broker chooses the fill; pre-fill deviation cannot be guaranteed, so actual fill deviation is checked afterwards.
- Market-without-FOK, Exchange and unknown modes are rejected. Each chart prints BROKER SYMBOL PREFLIGHT; both must show `entry_compatible=YES`.
- The private build bypasses login allowlist/local licence only in this EA. DEMO, hedging, symbol, permissions, risk, ledger and protective-order checks remain enforced.

## 2. Editable policy and exact lot sizing

| Input | Default | Basis |
|---|---:|---|
| Requested lot size | 0.01 | Exact volume; broker minimum, maximum and step apply |
| Risk per trade | 0.25% | Saved equity reference |
| Daily loss stop | 10.00% | Saved equity reference; broker-server day |
| Maximum margin use | 4.00% | Saved equity reference |
| Maximum open positions | 4 | Account positions plus active reservations |
| Total / per-symbol / per-strategy risk | 1.00 / 0.75 / 0.75% | Account-wide where applicable |
| Entry spread / deviation / quote age | 50 / 5 points / 3 sec | Editable |
| Order-intent lifetime | 10 sec | Editable |
| Position-confirmation timeout | 3 sec | Editable |
| Management timer | 500 ms | Editable; 100 ms minimum |

These are defaults, not code-level trading maxima. The lot input has no EA-specific 0.01 ceiling. The governor accepts the exact requested lot or denies it; it does not silently round down, reduce, increase or resize. It checks broker volume rules, stop loss in account currency, configured costs, per-trade/combined-risk budgets and margin.

The saved equity reference persists across restarts. Applying changed policy preserves it; resetting it is separate. Margin use is checked against saved equity in both admission and post-fill validation.

## 3. Account exposure

The governor is account-wide:
- All visible positions contribute to total/per-symbol risk, used margin and position count, including manual/other-EA positions.
- Active durable reservations not yet represented by visible positions also contribute. A matching position and reservation are counted once.
- Strategy risk is attributed through the EA ledger.
- Any pending account order blocks new entries because pending-order risk/remainder handling is not implemented.
- Existing positions without a usable server SL or a fresh quote cannot be measured and block new entries.
- Only one active reservation is allowed per strategy/symbol. STR-01 and STR-02 may each own a separate position on a symbol because the account is hedging.

These are intentional fail-closed exposure checks, not hidden lot/percentage caps.

## 4. Daily loss and persistent emergency halt

Daily P&L uses the broker-server calendar day: closed-deal profit, commission, swap and fees, plus current floating losses across account positions. Deposits/credits are excluded; floating gains do not offset realised losses. An older overnight floating loss can trigger the daily stop early.

The threshold is checked at admission and immediately before OrderSend. It blocks new entries for the rest of that broker day and is recalculated after rollover. It does not close positions or create a persistent HALT. A daily threshold crossed after an accepted order does not prevent that position's identity/protection/risk reconciliation.

Persistent HALT is for execution/reconciliation defects such as uncertain fills or identity, SL/TP, deviation, risk, margin or exposure mismatches. It does not auto-liquidate.

## 5. Durable ledger and locking

- Reservations are flushed before order submission. States include RESERVED, SUBMITTED, UNKNOWN, VISIBLE, CLOSING and RELEASED.
- The ledger has **no fixed intent-count cutoff**. It grows dynamically and fails closed if array allocation, file access or ledger validation fails.
- Each transaction replays the append-only ledger. A very large history can increase memory use and processing time; safe archive/compaction is not yet implemented.
- The exclusive FILE_COMMON lock retries transient error 5004 briefly and coordinates MT5 processes on the **same host**, not separate computers/VPS hosts.
- Uncertain/partial outcomes retain their reservation and are never blindly retried.

## 6. Entry, fill and close lifecycle

1. A strategy emits a versioned intent; strategy code does not call OrderSend.
2. E2 checks account identity/policy, daily stop, exact volume, stop risk, costs and account exposure/margin.
3. A durable reservation is committed under the exclusive lock.
4. E1 rechecks quote age, source-intent drift, entry spread, execution mode/FOK, volume and stop constraints.
5. The daily stop is checked again. A pre-send block releases only a RESERVED intent after proving no matching position/order exists. OrderCheck must pass; SUBMITTED is persisted; OrderSend is called once.
6. Broker/API acceptance is not a confirmed fill. Position visibility is polled **without blocking chart event processing**. The two strategies keep separate pending-confirmation records.
7. The editable timeout (3 seconds default) starts UNKNOWN/HALT if the position remains unconfirmed. No automatic retry is made.
8. Post-fill validation requires exact identity, approved volume, server-side SL **and TP**, actual entry deviation, stop risk, account exposure and margin.
9. A mismatch keeps UNKNOWN and persistent HALT. The EA does not normally manage or auto-liquidate that uncertain position. If SL/TP verification failed, do not assume server protection; inspect and manually close if either level is absent or wrong.
10. A close is risk-reducing: entry spread is not applied, but fresh quote, permissions and FOK remain required. Market close requests omit price/deviation; Request/Instant close requests use them. Closes are sent once; uncertain outcomes remain CLOSING/UNKNOWN.
11. Release requires a flat position, no matching order and position-ID history proving opposite-direction exits with equal total entry/exit volume.

Flat-history release accepts SL, TP, stop-out, EA closes with matching Magic Number, and fully reconciled manual terminal/mobile/web closes. It rejects reversals, close-by, mismatched IDs/symbol/direction, missing history and incomplete volume.

## 7. Orphaned submission recovery

A SUBMITTED/UNKNOWN reservation may have no position ID if the terminal restarts before the broker position becomes visible. When the position manager detects this state, it automatically persists a shared account HALT, blocking both strategies and both chart instances. The one-time owner input **Reconcile Unconfirmed Submissions** invokes an explicit history-reviewed recovery after a configurable grace period (60 seconds default).

Under the account lock, the governor:
- locates the unique active reservation for the selected symbol/Magic Number;
- checks live positions and working orders; any found exposure remains reserved;
- searches broker deal history and binds any identified position ID;
- releases only after complete flat-history verification, or when no live position/order/deal exists after the grace and the owner confirms history review, or a rejected/cancelled/expired order has unchanged remaining volume;
- leaves ambiguous, partial, unavailable or incomplete history reserved.

This does not clear the persistent HALT. HALT clearing remains a separate owner action and refuses while any position/order or active reservation remains. After no-fill release, the owner must clear the account HALT separately; a found position remains reserved until its flat history is fully verified.

## 8. Runtime cadence and known constraints

- Position/strategy timer is owner-editable: **500 ms default, 100 ms minimum**. Lower intervals increase terminal CPU use. Pending-fill checks also run on incoming ticks.
- Server-side SL/TP remains the intended protective fallback; timer-driven time/reversal exits may occur on the next configured timer event.
- Pending-order risk sizing, correlation/FX-factor concentration, peak-to-trough drawdown, IOC/RETURN partial-fill management and automated HALT liquidation are not implemented.
- FILE_COMMON locking is same-host only. The ledger has no fixed record-count cutoff, but very large history replay can slow the EA and needs tested archival/compaction before sustained high-volume production.
- CI compilation/source tests do not prove Tickmill terminal fills, actual slippage, close behaviour or profitability.

**Release boundary:** private controlled DEMO testing only. LIVE execution, community distribution and profitability claims are not approved.
