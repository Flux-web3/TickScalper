# DEMO Execution Test Plan v0.1.0

## Current owner status — 20 November 2026

The owner-only Tickmill-Demo submission passed unarmed identity/attachment for EURUSD and XAUUSD only. Both summaries report `NOT_ARMED_NO_TRADE` and no order/deal/position tickets. Negative preflight tests and paired BUY/SELL order lifecycle remain NOT RUN. PR #15 CI compiled E0 and E1/E2 probes at 0 errors / 0 warnings, but those probes have not yet been executed in the owner's terminal.

The next immediate STR-01 action is the separate synthetic candidate probe described in [the current testing protocol](TESTING_PROTOCOL.md). Community execution remains NOT APPROVED. This plan does not authorise trade execution or community distribution.

## Objective
Validate the mechanical MT5 order lifecycle on Tickmill DEMO: preflight, bounded sizing, protective stop, request/transaction/position reconciliation, close and final flat state. This does not validate strategy alpha, profitability or LIVE execution parity.

## Staged sequence
1. MetaEditor compile, static safety review and source/build/hash binding. Enter a unique pseudonymous Tester ID in each harness instance.
2. Unarmed attach to both EURUSD and XAUUSD charts with a pseudonymous Tester ID; collect exact contract/fill/execution metadata without setting a Magic Number or trade-risk inputs.
3. Negative preflight matrix: wrong environment, unsupported symbol (not EURUSD/XAUUSD family), missing identity, permissions and duplicate same-symbol exposure. Separately verify unarmed metadata preflight is not blocked by an unset Magic Number or risk/stop/spread/cost inputs, while the armed path fails closed if the Magic Number or any required trade input is missing or invalid. Verify that any failed position/order enumeration is treated as unknown exposure and blocks entry; where a test fixture can induce an enumeration failure safely, preserve the failure log and assert that the harness does not return a clear-symbol result.
4. Attach two independent instances concurrently: EURUSD on one chart and XAUUSD on another. Use separate Run IDs and Magic Numbers.
5. Complete a paired BUY round, then a paired SELL round using new identities for both instruments. The requests are independent and may trigger on different next-eligible ticks; this is not an atomic pair.
6. Independently reconcile risk, margin, fill prices, commission, swap and P&L.
7. Measure OrderCheck and OrderSend call durations separately, plus transaction-callback, position-poll detection (not precise fill timestamp) and close-call intervals; throttle repeated preflight-wait events so tick-rate logging does not dominate the measurements. Record terminal ping separately.
8. Gather execution context per instrument in parallel: spread, session, volatility, quote age, symbol contract settings, account leverage/margin mode, required/free margin, rejection codes and deal slippage. Keep separate datasets and reconcile combined account exposure.
9. Extend to rejection, partial-fill, stop-trigger, restart, disconnect and EA-removal scenarios only after the basic lifecycle passes. Test EA removal while any position or pending order exists and while request/close state is UNKNOWN/CLOSING; include an unexpected/unowned position on the symbol. Each case must trigger manual intervention and preserve the unresolved state in evidence.
10. Freeze reusable TradeIntent, RiskDecision, OrderRequest, ExecutionReport, PositionSnapshot and ExecutionEvent contracts before STR-01/STR-02 signal integration.

## Early-test constraints
- Tickmill DEMO only; no LIVE mode.
- EURUSD and XAUUSD tested concurrently; one chart-attached instance per instrument, one order and one position per run.
- 0.01-lot hard ceiling; broker minimum lot must fit.
- Positive account-currency loss budget with explicit commission/slippage reserves; the cost model must be confirmed before arming; allocate at most 50% of the combined demo-test loss budget to each instrument.
- Initial server-side SL required in the entry request.
- Market entry is FOK-only. Request/Instant execution modes permit FOK by mode; Market/Exchange modes require the explicit SYMBOL_FILLING_FOK flag. If FOK is unsupported, no order is sent. Any unexpected partial fill or working remainder order requires manual reconciliation.
- Unarmed metadata-only preflight does not require risk budget, stop/spread or cost-model values; these are mandatory when arming.
- Entry and exit deals must share the same stable position identifier.
- The one-second position-management timer must start successfully before arming; arm deadline is also checked before submission on every tick.
- OrderCheck must pass both its boolean result and its check-result return code (zero) before OrderSend is called.
- Per-instance margin no more than 2.0% of free margin; combined pair target no more than 4.0%. This is not a hard account-level cap until the shared account risk governor is implemented.
- Block stale quotes, excessive spread, permission faults and pre-existing exposure.
- Auto-close after the short test hold. Automatic retries are allowed only for the explicit transient reject codes `TRADE_RETCODE_REQUOTE`, `TRADE_RETCODE_PRICE_CHANGED` and `TRADE_RETCODE_PRICE_OFF`, after checking that no close order is pending. A `DONE` close result is never resent while the position remains visible; allow a bounded 10-second reconciliation window, then require manual intervention. `DONE_PARTIAL`, `PLACED`, timeout, connection, generic error, unknown and known non-transient rejection outcomes are not automatically retried. A flat position without a matched exit deal is REVIEW, not PASS.
- No grid, martingale, averaging, scale-in or automatic re-entry. Only the explicitly paired EURUSD/XAUUSD two-instance test is permitted; no other symbols or unrelated exposures.

## Metrics
Tester ID, Run ID, event ID/sequence, server timestamp and local monotonic timestamp; request/retcode; order/deal/position identifiers; requested and filled volume; reference/fill/exit prices; attached SL; account currency; leverage and margin mode; margin/free-margin share; planned loss; commission/slippage reserve; actual commission, swap, signed entry/exit slippage and realised P&L; spread and quote age; request-call time; first transaction callback time; position-poll detection time (with one-second polling caveat); close-call time; entry-side Bid/Ask/spread/quote timestamp/age; free margin/equity/balance; OrderCheck-reported margin/free-margin/equity; separate OrderCheck/entry/close retcodes; full position history volume, weighted prices, commission, swap, fees and realised P&L; terminal ping; failure/rejection reasons.

## Interpretation
Client-side request-call duration and callback timestamps are not pure network RTT or one-way broker processing time. Demo execution does not establish live liquidity or slippage. Harness P&L is not strategy evidence; there is no alpha logic.

## Pass criteria
A PASS run reconciles request -> order/deal -> stable position identifier -> position -> server-side protection -> close retcode -> complete position-history deal set -> weighted fills/costs -> flat. Total entry and exit volumes must match. No pending order of any Magic Number may remain on the symbol. Any unexpected exit reason, partial/remainder order, missing deal, volume mismatch, unknown ownership, uncertain close or residual pending order is REVIEW/MANUAL_INTERVENTION_REQUIRED, never PASS. Unknown entry requests are reconciled and never blindly retried. Retain every failed and rejected attempt.
