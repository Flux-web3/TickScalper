# E0 broker execution contract

## 1. Evidence vocabulary

| Label | What it proves | What it does not prove |
|---|---|---|
| `PREFLIGHT_PASS` | Local account, symbol, quote, stop, risk and margin checks passed | Server acceptance or a fill |
| `ORDER_CHECK_PASS` | MT5 request check returned success | Trade-server execution |
| `SEND_RETURNED` | The OrderSend call returned and its raw result was recorded | That a deal exists |
| `ORDER_ACKNOWLEDGED` | The server returned an order/request acknowledgement | That a deal exists |
| `BROKER_DEAL_CONFIRMED` | A matching deal ticket exists in MT5 history | That the resulting position is still open or protected |
| `POSITION_PROTECTED` | The matching live position was read and its server-side SL is non-zero | That it will never be changed by the broker |
| `CLOSED_CONFIRMED` | Entry/exit deals reconcile and the matching position is absent | Profitability |
| `UNKNOWN_HALTED` | The evidence is contradictory or incomplete; no new entry is allowed | That the trade failed or succeeded |

`OrderSend()==true`, `TRADE_RETCODE_DONE`, a non-zero order ticket, or a log that says “accepted” must never be labelled as a confirmed fill.

## 2. Lifecycle

`FLAT → INTENT_DURABLE → SUBMISSION_SENT → AWAITING_BROKER_EVIDENCE → DEAL_CONFIRMED → POSITION_PROTECTED → EXIT_DEALS_CONFIRMED → CLOSED_CONFIRMED`

Side paths:

- Explicit rejection with no order/deal: `NO_FILL_CONFIRMED`.
- Partial fill: preserve the filled exposure, halt new entries, and require operator reconciliation.
- Missing/invalid SL after a fill: `UNKNOWN_HALTED`; the existing position must be inspected and protected or closed by the operator.
- Send timeout, contradictory order/deal/position data, missing history, or a deal without a matching intent: `UNKNOWN_HALTED`.
- No automatic retries, duplicate submissions, silent volume resizing or inferred closure.

## 3. Correlation and ordering

MQL5 can emit multiple transactions for one request, and transaction arrival priority is not guaranteed. E0 therefore:

1. Creates a unique local intent ID and durably records the complete request inputs before sending.
2. Uses one in-flight test request per magic/symbol and a persistent one-shot lock.
3. Records every `OnTradeTransaction` callback with its transaction type and raw identifiers.
4. Identifies entry deals by the E0 magic, symbol and order ticket, then joins exit deals by `DEAL_POSITION_ID`. Closing deals are not filtered by magic because a broker-generated SL/TP close may carry a different deal magic.
5. Treats transaction callbacks as event notifications, then reconciles against current positions, active orders and history.
6. Deduplicates deal evidence by broker deal ticket. Re-reading the same deal must not increase filled volume.
7. Does not assume order, deal and position callbacks arrive in a particular order.
8. Requires the actual open position and server SL to be observable before marking it protected.
9. Requires historical exit-deal volume to reconcile against entry volume before marking it closed.

The transaction handler must remain short. Detailed reconstruction belongs in the timer reconciliation path, not in a long-running callback.

## 4. Risk and execution constraints

- Demo account only; live and contest accounts are rejected.
- Hedging account only for the first E0 chart.
- Exact account currency must match the configured currency (default `USD`); the commission reserve is denominated in that account currency.
- Exact expected broker company, server and symbol are mandatory; no guessed suffixes.
- One position at most on the symbol; no existing pending order or position on the chart symbol is allowed at submission.
- Test volume must conform to the broker's min/max/step.
- Initial server-side SL is mandatory and must satisfy broker stop-distance constraints.
- Estimated loss at the SL plus the configured round-turn cost reserve must not exceed 2% of current balance. This is an E0 one-order cap; future daily/lifetime/portfolio controls are a separate phase.
- Current margin plus the new order's calculated margin must not exceed 30% of current balance; the new order must also fit inside available free margin.
- Current spread must be within the configured limit.
- `OrderCheck` must succeed before the one allowed submission.
- Fill price adverse deviation is checked against the raw, unrounded value. Exactly-at-limit is allowed; strictly over the limit halts. The threshold is not rounded before comparison.
- No change is made to the owner's previously chosen 2% per-trade ceiling, 10% daily-loss setting, or 20% lifetime-loss setting for later governor design. E0 does not claim to implement the latter two.

## 5. Required tests

1. Send acknowledgement with no deal remains pending, not filled.
2. `TRADE_RETCODE_DONE` with no deal remains pending, not filled.
3. A matching broker deal establishes fill evidence.
4. Deal-before-send-response ordering reconciles.
5. Duplicate deal ticket does not double-count volume.
6. Partial fill followed by cancel/reject halts and preserves the filled position.
7. Full fill without a readable server SL halts.
8. Full fill with a readable server SL becomes protected.
9. Missing live position without matching exit history halts.
10. Closed state requires matched entry/exit history and no open position.
11. Exactly-at-limit adverse deviation is accepted; any positive amount above it is rejected.
12. Risk at the hard cap is accepted; above it is rejected.
13. Unknown send outcome blocks further submissions.
14. Duplicate/manual second submission is blocked.
15. Overfill, volume mismatch, duplicate event and conflicting history are fail-closed cases.
16. Reconciliation after EA restart reconstructs from persisted request metadata, the original request time and broker history.
17. Broker SL/TP exit deals are joined by position identifier even if their deal magic differs from the entry magic.
18. Current margin plus calculated order margin cannot exceed the 30% account-margin cap.

## 6. Runtime evidence required

The first owner test is one manual EURUSD-family DEMO order on the exact pinned Tickmill server/symbol. E0 is not to be installed on XAUUSD or multiple charts during the first proof.

A runtime PASS requires all of the following to match:
- the E0 event journal;
- MT5 Experts log;
- MT5 Trade tab (actual open position and server SL);
- MT5 History tab (actual order and entry/exit deal tickets, prices, volumes, commission and realised result);
- the final broker-side position state.

No build, model test, static test, log message or screenshot of the EA panel substitutes for broker-side order/deal evidence.
