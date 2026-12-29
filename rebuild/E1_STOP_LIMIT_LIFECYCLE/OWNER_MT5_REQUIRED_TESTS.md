# Tests that still require the owner's MT5 terminal (Tickmill DEMO only)

None of these were run by this build. Nobody but the owner logs in. Credentials never go into the repository, the chat or a log. Use a **fresh, empty Tickmill DEMO account**, the harness only and **0.01 lot**. Never use LIVE.

For every step, capture timestamped screenshots or exports of the **Experts**, **Journal**, **Trade** and **History** tabs, plus a copy of `Common\Files\TickScalper\PendingOrders\*.events` and `Common\Files\TickScalper\SharedRisk\*` taken *after* the step. Do not edit or delete these files.

| ID | Test | How | Pass evidence |
|---|---|---|---|
| T1 | Attach and observe | Attach the harness in `OBSERVE_ONLY` with periodic reconciliation on | Account fingerprint line prints with no login. No order/deal appears in History. |
| T2 | Second instance refused (D7) | Attach a second harness on another chart, same account | `ANOTHER_INSTANCE_ACTIVE_FOR_THIS_ACCOUNT` printed. The second instance fails INIT. |
| T3 | OrderCheck pass/fail | Armed SUBMIT with a valid request, then a deliberately invalid one (SL inside the stops level) | Invalid: `ORDERCHECK_FAILED_NO_ORDER_SENT_RESERVATION_RELEASED`, nothing in Trade/History. |
| T4 | Placement + working | Armed SUBMIT, trigger far from price | Journal `ACKNOWLEDGED → WORKING`. Trade tab shows a Stop-Limit with SL and a 300 s expiry. Same ticket. |
| T5 | Expiry | Leave T4 to expire | History state Expired. Journal `CANCELLED_NO_FILL`. Ledger `RELEASE_PENDING`. No HALT. |
| T6 | Operator cancel | New intent, then armed `CANCEL_ONE_PENDING` | One remove request. `CANCEL_REQUESTED → CANCEL_ACKNOWLEDGED → CANCELLED_NO_FILL`. A second cancel is refused. |
| T7 | Activation + full fill | Trigger near price (owner-supervised) | Same ticket becomes Limit. Deal `DEAL_ORDER` = ticket. Journal `PROTECTED`. Position has the server SL. |
| T8 | Server SL/TP close (D2) | Let T7 hit SL/TP (no harness close) | Journal `CLOSED_CONFIRMED`. Ledger `RELEASE`. No permanent HALT. |
| T9 | Restart recovery | Remove/re-attach or restart the terminal while WORKING, ACTIVATED and PROTECTED | Same journal state after restart. No new order or remove request in History. |
| T10 | Partial fill (D1) | Only if the broker produces one; not inducible at 0.01 | HALT latched. Full reservation kept. **No automatic remove request.** One operator cancel only. |
| T11 | Lock contention (D6) | Open the account journal in another program during reconciliation (read-only copy recommended) | Either a success within ~80 ms or a fail-closed reason. No duplicate request. |

Restart in `SENDING`, OrderSend timeout, conflicting position identity, failed releases and failed appends cannot be induced safely on a broker. They remain model-tested only (Python reference model and source policy).
