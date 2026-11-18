# STR-01 Tickmill DEMO Execution Harness v0.1.0

**Status: development source only — not compiled or executed in MT5. No EX5 exists. Do not arm this draft.**

A one-shot execution lifecycle test utility. It is not a strategy and is separate from the v0.4.2 read-only observer and PR #9 historical Strategy Tester coverage probe.

## Hard restrictions

- Tickmill DEMO only: exact DEMO account mode, Tickmill company token and exact Tickmill-Demo server. LIVE, CONTEST and Strategy Tester are refused.
- Exact Market Watch symbol required; first instrument is EURUSD only.
- One market request maximum per unique Run ID. Do not run duplicate harness instances or concurrent writers in one terminal.
- Default arming is OFF. An order requires both InpArmExecution=true and InpArmToken=ARM_STR1_DEMO_<RUN_ID>.
- One symbol, one position, one order per run. Existing positions or pending orders on that symbol block entry.
- Hard volume ceiling is 0.01 lot. Sizing rounds down to broker volume step.
- Stop exposure is calculated with OrderCalcProfit plus explicit round-turn commission and adverse-slippage reserves. Minimum-volume overflow blocks entry.
- Margin is estimated with OrderCalcMargin; projected use must be no more than 5% of free margin.
- The initial server-side stop is included in the OrderCheck and OrderSend request. The filled position and actual server-side stop must be confirmed before the hold timer starts.
- One synchronous entry request only. Unknown outcomes are reconciled; entry is never retried. Close attempts are bounded. EA removal with an open position triggers urgent manual intervention.
- No strategy signals, re-entry, grid, martingale, averaging, scale-in, trailing or multi-symbol behaviour.

## Measurements

Exact broker/account/symbol identity; account currency, leverage and margin mode; symbol stops/freeze levels and execution/filling modes; terminal ping reading; quote age and spread preflight; planned stop-loss exposure; planned margin/free-margin share; OrderCheck/OrderSend retcodes; synchronous API duration; first trade-transaction callback interval; position-confirmation interval; actual volume, entry/exit price, commission, swap and realised deal P&L; close attempts.

Client-side timings are not pure network RTT, one-way broker latency or matching-engine latency. Terminal ping is a separate platform-reported measurement. Report them separately and use repeated samples by session.

Leverage is observed, not changed. Margin requirements are calculated from current broker/account/symbol conditions. Leverage does not reduce underlying position risk.

## Compile and test sequence

1. Compile in MetaEditor attached to the intended Tickmill terminal. Require zero errors and zero warnings. Record terminal/MetaEditor builds, source commit and EX5 SHA-256.
2. Complete static source review: DEMO-only, tester refusal, one-shot entry, bounded close retries, no strategy wiring and no LIVE branch.
3. Attach with InpArmExecution=false. Verify identity and symbol metadata, then confirm zero orders.
4. Run negative tests: wrong company/server/symbol/account mode, missing/duplicate Run ID, zero Magic Number, missing risk budget, volume cap, invalid stop/spread, wrong arm token and disabled permissions. Each must fail closed before order submission.
5. Review all settings and verify the terminal is on the exact Tickmill DEMO server. Use a new Run ID and Magic Number.
6. Run one supervised BUY lifecycle. Reconcile order/deal/position/protection/close.
7. Run one supervised SELL lifecycle with a different Run ID and Magic Number.
8. If manual intervention is raised or a position remains open, stop every test and resolve it in the DEMO terminal before resuming.

**No test order is authorised by this source draft. MetaEditor compilation and negative tests come first.**

## Inputs

InpExpectedSymbol must equal the precise EURUSD symbol string shown by Market Watch. InpRiskBudgetAccountCurrency is a small positive amount in the account deposit currency. There is no universal safe amount: account currency, contract terms, minimum volume and stop distance determine exposure.

Set stop distance, maximum spread, commission reserve, slippage reserve, margin cap and deviation using verified Tickmill conditions. If minimum volume cannot fit risk and margin budgets, the correct result is no trade.

## Evidence output

Common Files folder: Terminal\Common\Files\TickScalper\STR1_DEMO_EXECUTION\

Each run produces:
- STR1_EXEC_<RunId>_events.csv
- STR1_EXEC_<RunId>_summary.csv
- STR1_EXEC_<RunId>_CONSUMED.lock

Preserve complete Experts and Journal logs, exact .set inputs, symbol specification, account/server evidence with login identifiers redacted, terminal/MetaEditor builds, source commit, EX5 SHA-256, MT5 History reconciliation and screenshots of protected-position and final flat states.

## Acceptance gates

- [ ] MetaEditor: zero errors and zero warnings; exact build numbers recorded.
- [ ] Static review confirms DEMO-only, tester refusal, one-shot entry and no strategy wiring.
- [ ] Unarmed attach sends no request.
- [ ] Negative identity, risk, volume, margin, stop and permission tests fail closed.
- [ ] BUY and SELL tested separately.
- [ ] OrderCheck and OrderSend results reconcile with MT5 history.
- [ ] Position direction, Magic Number, volume and attached server-side SL verified.
- [ ] Close lifecycle ends flat with no pending order or residual exposure.
- [ ] Planned risk and margin independently recalculated.
- [ ] Commission, swap, actual fill prices and realised P&L reconciled.
- [ ] API-call, transaction-callback and terminal-ping metrics reported separately.
- [ ] EX5 SHA-256 matches delivered binary and source revision.
- [ ] Compiled ZIP delivered in ChatGPT with EX5, matching MQ5, settings, compile proof, logs, CSVs, manifest and status review.

## Out of scope for v0.1.0

Partial-fill stress, multi-deal aggregation, induced disconnect/restart recovery, rejection/requote stress matrix, execution-mode comparison, volume ladder/slippage curves, latency percentile campaign, shared multi-symbol governor, copy trading, strategy signal wiring and LIVE micro-execution.

## Reusable architecture

STR-01, STR-02 and later strategies should emit a common versioned trade intent. A shared execution/risk layer validates that intent and owns broker routing, order lifecycle, position reconciliation and portfolio-level limits. Strategy modules must not duplicate broker execution.

The no-trade Strategy Tester coverage probe is a parallel historical-data workstream, not a prerequisite for beginning DEMO execution testing. Keep collecting/validating market data during execution testing. Historical coverage remains necessary before accepting historical strategy-performance claims, not before beginning the mechanical order-lifecycle tests.
