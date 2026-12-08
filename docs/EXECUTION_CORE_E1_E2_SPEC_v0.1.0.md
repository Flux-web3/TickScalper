# E1/E2 — shared MT5 execution adapter and account-risk governor

**Document type:** as-built implementation reference  
**Applies to:** private owner-test EA v0.1.1 in PR #19  
**Last reconciled:** 8 December 2026

This replaces the original 20 November design snapshot. Read this document together with the [current testing protocol](TESTING_PROTOCOL.md) and [plain-language owner guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

## 1. Runtime boundary

- Dedicated **Tickmill-Demo** account only; exact server/account identity is checked.
- **Retail hedging** account required. Strategy Tester and LIVE account modes are rejected.
- Only EURUSD and XAUUSD symbol families are supported (the broker's exact symbol suffix is retained).
- The current entry adapter supports price-bounded **Request/Instant** execution with **FOK**. Market/Exchange entry execution is deliberately rejected because the configured pre-fill price-deviation limit cannot be guaranteed for those modes.
- Each chart prints `BROKER SYMBOL PREFLIGHT` with its actual `SYMBOL_TRADE_EXEMODE`, filling flags and `entry_compatible` result. Do not enable entries if either chart reports `entry_compatible=NO`.
- The private owner-test EA defines `STR1_DEMO_TEST_BUILD_BYPASS_ACCOUNT_LICENSE`; this bypasses login/licence enforcement only in this test build. It does not bypass Tickmill server, DEMO, hedging, symbol, permissions, risk, ledger or protective-stop checks.

## 2. Editable policy and exact lot sizing

The Inputs tab is the source of normal owner trading limits. Current defaults are:

| Input | Default | Basis |
|---|---:|---|
| Requested lot size | 0.01 | Exact volume request; broker minimum, maximum and step apply |
| Risk per trade | 0.25% | Saved equity reference |
| Daily loss stop | 10.00% | Saved equity reference |
| Maximum margin use | 4.00% | Saved equity reference |
| Maximum open positions | 4 | Account-wide positions plus active reservations |
| Total open risk | 1.00% | Saved equity reference; account-wide |
| Per-symbol risk | 0.75% | Saved equity reference; account-wide |
| Per-strategy risk | 0.75% | Saved equity reference; attributed through reservations |
| Entry spread / deviation / quote age | 50 points / 5 points / 3 seconds | Editable; spread applies to entry, deviation to entry and close, quote age to entry/exposure/close |
| Order-intent lifetime | 10 seconds | Editable |

These are defaults, not code-level maximums. The lot input has no EA-specific 0.01 ceiling. The governor accepts the exact requested lot or denies it; it does not silently round down, reduce, increase or resize the request. It verifies the live broker minimum/maximum/step, calculates the proposed stop-loss and configured costs in account currency, and checks per-trade, total, symbol, strategy and margin budgets.

The saved equity reference is reused across restarts. Applying changed policy settings preserves it; resetting the reference is a separate one-time maintenance action. The margin ceiling is calculated from that saved reference in both pre-trade and post-fill validation. The broker's real free margin and OrderCheck result remain separate execution constraints.

## 3. Account exposure semantics

The governor measures the account, not only this EA:

- Every open account position contributes to total risk, per-symbol risk, used margin and the account-wide position count, including manual trades and positions opened by other EAs.
- An existing position must have a usable server-side SL and a fresh, valid quote so its stop exposure can be measured. Missing/uncomputable protection or stale/unavailable exposure data blocks new entries.
- Any pending order anywhere on the account blocks new entries. Pending-order sizing/remainder semantics are not implemented in v0.1.
- Active durable EA reservations not yet represented by a visible position also contribute risk, margin and position count. A reservation matched to a live position is not double-counted.
- Per-strategy risk is attributed from the EA reservation ledger; an external position without a matching reservation still contributes to total and per-symbol exposure.
- Only one active reservation is allowed per strategy/symbol. STR-01 and STR-02 can each own a separate position on the same symbol because the required account mode is hedging. A strategy cannot stack a second active position on its own symbol.

The account-wide restrictions are deliberate fail-closed protections, not hidden lot-size or percentage caps.

## 4. Daily loss and persistent emergency halt

Daily net P&L is calculated over the current **broker-server calendar day** from deal profit, commission, swap and fees, plus current floating losses across account positions. Deposits, credits and similar cash movements are excluded; floating gains do not offset realised losses in this conservative daily calculation.

When the daily threshold is reached, the governor denies new entries for the remainder of that broker day. It checks the threshold at reservation/admission and again immediately before OrderSend, then recalculates after broker-day rollover. If the threshold is crossed only after an order has been accepted, post-fill integrity checks still reconcile its position, stop, volume, price and account-risk budgets; that existing protected position remains manageable and the daily stop blocks the next entry. A daily threshold is not converted into a persistent emergency HALT and does not automatically close existing positions. The cash threshold itself remains tied to the saved equity reference until the owner deliberately changes or resets that policy.

A separate persistent HALT is reserved for serious execution/reconciliation anomalies, such as an uncertain fill or a post-fill identity, stop, risk or margin mismatch. It blocks all new account entries across MT5 processes sharing the same Common Files host. It does not automatically liquidate an open position.

Recovery is controlled by the one-time `Clear Persistent Emergency Halt` input. The underlying cause must first be resolved; the account must have no positions, no pending orders and no active reservations; global Algo Trading and both EA master switches must be OFF. Set the input ON on one chart only, reinitialise, verify the success message, turn it OFF and reinitialise both charts. The governor refuses to clear while any reservation is unresolved.

## 5. Durable ledger and locking

- Risk reservations are written and flushed before order submission. The append-only ledger records reservation, submission, unknown, visible, closing and release transitions.
- The account lock uses exclusive `FILE_COMMON` access and retries only error 5004 briefly. This coordinates MT5 processes on the **same host**; it is not distributed locking across separate computers or VPS hosts.
- The ledger currently has a technical capacity of 50,000 unique intent records and fails closed at capacity. This is not a user-configurable trading limit; safe snapshot/rotation/archival with integrity verification is required before long-duration high-volume production use.
- Uncertain or partial outcomes retain their reservation and are never blindly retried.

## 6. Entry, fill and close lifecycle

1. STR-01 or STR-02 produces a versioned intent; strategy code does not submit broker orders directly.
2. E2 checks policy binding, exact account identity, the account's existing exposure, the daily stop, exact volume, proposed stop-loss risk, configured costs and margin.
3. A durable reservation is committed under the exclusive account lock.
4. E1 rechecks the quote, freshness, entry spread, deviation, broker volume/stop constraints, execution mode and FOK.
5. The governor rechecks the daily stop immediately before submission. If it fails, the adapter releases the unused RESERVED row only if no matching position/order exists. `OrderCheck` must pass. E1 marks the reservation SUBMITTED and calls `OrderSend` once.
6. API acceptance is not a confirmed fill. The adapter reconciles the live position and verifies symbol, Magic Number, side, volume, stable position identifier, attached SL/TP and actual fill-price deviation.
7. A post-fill identity, volume, stop, entry-deviation, risk, margin or exposure mismatch retains UNKNOWN and a persistent HALT for manual reconciliation. A daily P&L threshold reached after order acceptance is not an integrity mismatch; the protected position is reconciled and the daily stop blocks later entries. The server-side initial SL/TP is part of the entry request.
8. A close is a risk-reducing action. The entry spread ceiling is not applied to closes; a close still requires a fresh valid quote, trading permissions and FOK. Only the durably owned position may be closed.
9. An uncertain/partial close remains CLOSING/UNKNOWN and is not blindly retried.
10. A reservation is released only after the position is flat, no matching order remains, and position-ID history confirms opposite-direction exits and equal total entry/exit volume.

Flat-history release accepts broker SL, TP and stop-out exits, EA closes with matching Magic Number, and manual terminal/mobile/web closes. It still rejects reversals, close-by, position-ID/symbol/direction mismatches, missing history and incomplete volume reconciliation.

## 7. Known constraints requiring explicit acceptance

- Market/Exchange entry modes are not supported by this version. The startup diagnostic exposes the actual symbol mode; do not bypass this guard simply to force an order. A market-execution implementation needs its own post-fill slippage and risk remediation design.
- Pending orders and unprotected/unmeasurable external positions block all new account entries.
- FOK is required to avoid ambiguous partial-close/working-remainder states.
- An emergency HALT does not auto-close positions; the owner must keep server-side protection in place and reconcile.
- The local FILE_COMMON lock does not coordinate different physical hosts.
- The 50,000-record ledger capacity is a technical storage ceiling; implement and test archival/compaction before high-volume production.
- Compile/source tests do not prove Tickmill terminal fills, actual slippage, close behaviour or profitability.

**Current release boundary:** private controlled DEMO testing only. LIVE execution, community distribution and profitability claims are not approved.
