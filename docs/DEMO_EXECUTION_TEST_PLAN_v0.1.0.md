# DEMO Execution Test Plan v0.1.0

## Objective
Validate the mechanical MT5 order lifecycle on Tickmill DEMO: preflight, bounded sizing, protective stop, request/transaction/position reconciliation, close and final flat state. This does not validate strategy alpha, profitability or LIVE execution parity.

## Staged sequence
1. MetaEditor compile, static safety review and source/build/hash binding.
2. Unarmed attach and identity-only verification.
3. Negative preflight matrix: wrong environment, symbol, inputs, permissions and duplicate exposure.
4. One supervised BUY lifecycle.
5. One supervised SELL lifecycle with a new Run ID and Magic Number.
6. Independently reconcile risk, margin, fill prices, commission, swap and P&L.
7. Measure repeated client-call, transaction-callback and position-confirmation intervals; record terminal ping separately.
8. Gather execution context in parallel: spread, session, volatility, quote age, symbol contract settings, account leverage/margin mode, required/free margin, rejection codes and deal slippage.
9. Extend to rejection, partial-fill, stop-trigger, restart and disconnect scenarios only after the basic lifecycle passes.
10. Freeze reusable TradeIntent, RiskDecision, OrderRequest, ExecutionReport, PositionSnapshot and ExecutionEvent contracts before STR-01/STR-02 signal integration.

## Early-test constraints
- Tickmill DEMO only; no LIVE mode.
- EURUSD only; one symbol, one order and one position per run.
- 0.01-lot hard ceiling; broker minimum lot must fit.
- Positive account-currency loss budget with explicit commission/slippage reserves.
- Initial server-side SL required in the entry request.
- Projected margin no more than 5% of free margin.
- Block stale quotes, excessive spread, permission faults and pre-existing exposure.
- Auto-close after the short test hold; bounded retries; manual alert if not flat.
- No grid, martingale, averaging, scale-in, automatic re-entry or multi-symbol exposure.

## Metrics
Request/retcode; order/deal/position identifiers; requested and filled volume; reference/fill/exit prices; attached SL; account currency; leverage and margin mode; margin/free-margin share; planned loss; commission/slippage reserve; actual commission, swap and realised P&L; spread and quote age; request-call time; first transaction callback time; position-confirmation time; close-call time; terminal ping; failure/rejection reasons.

## Interpretation
Client-side request-call duration and callback timestamps are not pure network RTT or one-way broker processing time. Demo execution does not establish live liquidity or slippage. Harness P&L is not strategy evidence; there is no alpha logic.

## Pass criteria
A PASS run reconciles request -> order/deal -> position -> server-side protection -> close -> flat, with no duplicate, unexplained position, protection gap, identity mismatch or risk/margin breach. Unknown request outcomes require reconciliation and may not be retried. Retain every failed and rejected attempt.
