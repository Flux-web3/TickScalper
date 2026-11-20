# STR-01 Tickmill DEMO Execution Harness v0.1.0

**Status: native MetaEditor build verified — EX5 generated. Tickmill-Demo runtime and broker order-cycle acceptance are still pending.**

The EA is an execution-test harness, not STR-01's alpha strategy. The default `InpArmExecution=false` is the intentional safe starting configuration for metadata/preflight. Arming is a separate one-shot DEMO test action after instrument-specific contract, spread, stop, commission, slippage, risk-budget and margin inputs have been confirmed from the actual Tickmill-Demo terminal. Do not use this harness on LIVE.

A one-shot execution lifecycle test utility. It is not a strategy and is separate from the v0.4.2 read-only observer and PR #9 historical Strategy Tester coverage probe.

## Hard restrictions

- Tickmill DEMO only: exact DEMO account mode, Tickmill company token and exact Tickmill-Demo server. LIVE, CONTEST and Strategy Tester are refused.
- The supported instrument families are EURUSD and XAUUSD (gold). Exact Market Watch symbol is required, including any suffix.
- One market request maximum per unique Run ID. Do not run duplicate harness instances or concurrent writers in one terminal.
- Default arming is OFF. Unarmed metadata preflight needs no Magic Number or trade-risk/cost values. An order requires InpArmExecution=true, a non-zero unique Magic Number, confirmed cost model and InpArmToken=ARM_STR1_DEMO_<RUN_ID>.
- One symbol, one position and one order per run. Run two instances concurrently: EURUSD and XAUUSD. Each requires its own unique Run ID, symbol lock and evidence bundle; an armed run additionally requires a unique non-zero Magic Number. Existing positions or pending orders on that symbol block entry.
- Hard volume ceiling is 0.01 lot. Sizing rounds down to broker volume step.
- Stop exposure is calculated with OrderCalcProfit plus explicit round-turn commission and adverse-slippage reserves. Minimum-volume overflow blocks entry.
- Margin is estimated with OrderCalcMargin; each chart instance is capped at 2.0% of free margin. One EURUSD plus one XAUUSD instance therefore has a combined target ceiling of 4.0% of free margin, leaving headroom below 5%.
- The initial server-side stop is included in the OrderCheck and OrderSend request. The filled position and actual server-side stop must be confirmed before the hold timer starts.
- Market entry requires Fill-or-Kill (FOK). Request/Instant execution modes permit FOK by execution mode; Market/Exchange modes require the explicit SYMBOL_FILLING_FOK flag. If FOK is not permitted, the harness refuses to trade rather than falling back to IOC or RETURN. Unexpected partial fills or remainder orders raise manual intervention.
- One synchronous entry request only. Unknown outcomes are reconciled; entry is never retried. Close attempts are bounded; an uncertain close outcome is never retried automatically and requires manual account reconciliation. A flat position without a matched exit deal is REVIEW, not PASS. EA removal with any position on the symbol (including an unexpected/unowned Magic Number), any pending order, or an unresolved UNKNOWN/CLOSING request state triggers manual intervention; removing the EA does not resolve an ambiguous broker outcome.
- No strategy signals, re-entry, grid, martingale, averaging, scale-in or trailing. Each EA instance handles one chart symbol only; the supervised two-symbol test uses two independent instances and is not a production portfolio-risk engine.

## Measurements

Exact broker/account/symbol identity; account currency, leverage and margin mode; symbol stops/freeze levels and execution/filling modes; terminal ping reading; quote age and spread preflight; planned stop-loss exposure; planned margin/free-margin share; OrderCheck/OrderSend retcodes; separate OrderCheck and OrderSend call durations; first trade-transaction callback interval; one-second position-poll detection interval (not a precise server fill timestamp); actual volume, entry/exit price, signed adverse/favourable slippage points, commission, swap and realised deal P&L; close attempts.

Client-side timings are not pure network RTT, one-way broker latency or matching-engine latency. Terminal ping is a separate platform-reported measurement. Report them separately and use repeated samples by session.

Leverage is observed, not changed. Margin requirements are calculated from current broker/account/symbol conditions. Leverage does not reduce underlying position risk.

## Current acceptance status — 18 November 2026

- MetaEditor compile: **PASS — 0 errors, 0 warnings**.
- EX5 generation and SHA-256: **PASS**.
- Python source-policy CI: **PASS — 49/49** on PR #10.
- MT5 local terminal attach / load / unarmed metadata preflight: **NOT RUN**.
- Tickmill-Demo negative preflight matrix: **NOT RUN**.
- Paired EURUSD/XAUUSD DEMO BUY and SELL lifecycle, including history reconciliation: **NOT RUN**.
- LIVE trading, strategy signal integration, and community distribution: **NOT APPROVED**.

## Compile and test sequence

1. **Native compile completed:** MetaEditor 5.0.0.6324 compiled the current PR #10 harness with 0 errors and 0 warnings. EX5 SHA-256: `50E27918F4BBE5C62722D2E531EAFBFCCD33BBCC90D2F889090B177882C95710`. CI run: https://github.com/Flux-web3/TickScalper/actions/runs/44343542567 . This is a Windows-hosted MetaEditor build; still record the local Tickmill terminal build and verify the EX5 loads on the actual user terminal.
2. Complete static source review: DEMO-only, tester refusal, one-shot entry, bounded close retries, no strategy wiring and no LIVE branch.
3. Attach with InpArmExecution=false. Verify identity and symbol metadata, then confirm zero orders.
4. Run negative tests: wrong company/server/symbol/account mode, missing/duplicate Tester ID or Run ID, zero Magic Number, missing risk budget, volume cap, invalid stop/spread/cost model, wrong arm token and disabled permissions. Trade-specific invalid inputs must block only the armed path; unarmed preflight must remain able to capture identity and symbol metadata without those risk inputs.
5. Review all settings and verify the terminal is on the exact Tickmill DEMO server. Use a new Run ID and Magic Number.
6. Run EURUSD and XAUUSD concurrently in two separate chart instances with exact symbol, unique Run ID/Magic Number, and instrument-specific stop, spread, commission and slippage settings. Requests are independent and need not trigger at the exact same millisecond.
7. Complete one paired BUY round, then a paired SELL round with fresh Run IDs and Magic Numbers. Reconcile each symbol and then combined account risk/margin.
8. Allocate at most 50% of the approved combined loss budget to each instrument. No unrelated manual or EA positions/orders are allowed on the test account during pair runs.
9. If either instance raises manual intervention or a position remains open, stop both test streams and resolve account state before resuming.

**No test order is authorised by this source draft. MetaEditor compilation and negative tests come first.**

## Inputs

Set InpTesterId to a pseudonymous 6–24 character identifier matching your evidence folder (for example TESTER-001 or OWNER-001). It is mandatory and is written to every event and summary. Use a unique InpRunId for each instrument/direction test; never reuse a Run ID.

InpExpectedSymbol must equal the exact EURUSD or XAUUSD symbol string shown by Market Watch. Tickmill's published canonical gold symbol is XAUUSD, not ZAUUSD; an account suffix may be present. Each instrument has different contract, point/tick, volume-step, stop/freeze and spread settings; never copy EURUSD parameters to XAUUSD. InpRiskBudgetAccountCurrency is a small positive amount in the account deposit currency **for armed runs only**. During an unarmed metadata preflight, the Magic Number, risk budget, stop distance, spread limit, commission/slippage/fee reserves, margin cap and arm token are not required to be populated because no order can be submitted. A non-zero Magic Number and every trade-specific input become mandatory only for an armed run. There is no universal safe amount: account currency, contract terms, minimum volume and stop distance determine exposure.

After the unarmed preflight has recorded the exact symbol contract, set stop distance, maximum spread, commission reserve, other-fee reserve, slippage reserve, margin cap and deviation using verified Tickmill conditions. Set InpCostModelConfirmed=true only after the commission/fee/slippage assumptions have been checked for that DEMO account and symbol. An armed order is refused while this flag is false. If minimum volume cannot fit risk and margin budgets, the correct result is no trade.

## Evidence output

Common Files root: Terminal\Common\Files\TickScalper\STR1_DEMO_EXECUTION\T_<TesterId>\

Each run produces:
- STR1_EXEC_<RunId>_events.csv
- STR1_EXEC_<RunId>_summary.csv
- STR1_EXEC_<RunId>_CONSUMED.lock

The source creates one directory per Tester ID, then one bundle per unique Run ID. The summary includes the exact .set trade-risk values, commission/fee/slippage reserves, pre-entry Bid/Ask/spread/quote age, free margin/equity/balance, OrderCheck margin report, and separate OrderCheck/entry/close retcodes.

The event CSV includes Tester ID, Run ID, event ID/sequence, server time and local monotonic microseconds. The summary records exact symbol contract properties and terminal build. Preserve complete Experts and Journal logs, exact .set inputs, symbol specification, account/server evidence with login identifiers redacted, terminal/MetaEditor builds, source commit, EX5 SHA-256, MT5 History reconciliation and screenshots of protected-position and final flat states.

## Acceptance gates

- [ ] MetaEditor: zero errors and zero warnings; exact build numbers recorded.
- [ ] Static review confirms DEMO-only, tester refusal, one-shot entry and no strategy wiring.
- [ ] Tester ID is non-empty, pseudonymous and consistent with the evidence directory.
- [ ] Event CSV header/rows reconcile, event sequence is monotonic and symbol contract snapshot is captured.
- [ ] Unarmed attach sends no request and can capture symbol metadata with Magic Number and trade-risk inputs unset.
- [ ] Negative identity, risk, volume, margin, stop and permission tests fail closed.
- [ ] Armed execution refuses an unconfirmed commission/slippage cost model.
- [ ] OrderCheck succeeds with both a true function result and the successful check-result retcode (zero).
- [ ] FOK is permitted for each instrument: Request/Instant mode permits it by execution mode; Market/Exchange mode must advertise SYMBOL_FILLING_FOK. Any unexpected partial fill or working remainder is escalated and cannot pass.
- [ ] A one-second management timer starts before arming; arm expiry is checked on the tick path.
- [ ] Entry and exit deals reconcile to the same stable MT5 position identifier.
- [ ] EURUSD and XAUUSD run concurrently with separate Run IDs and Magic Numbers.
- [ ] Paired BUY and paired SELL rounds are reconciled independently and then at account level.
- [ ] OrderCheck, entry and close retcodes are separately recorded; their account/history implications reconcile with MT5 History.
- [ ] Position direction, Magic Number, volume and attached server-side SL verified.
- [ ] Close lifecycle ends flat with complete position-history reconciliation, matching entry/exit volume and no pending order of any Magic Number on that symbol.
- [ ] CTrade close retcodes are checked; timeout/connection/processing ambiguity is escalated instead of blindly retried.
- [ ] Planned risk and margin independently recalculated.
- [ ] Commission, swap, DEAL_FEE, actual weighted fill/exit prices, signed slippage and realised P&L reconciled against full position history.
- [ ] API-call, transaction-callback and terminal-ping metrics reported separately.
- [ ] EX5 SHA-256 matches delivered binary and source revision.
- [ ] Compiled ZIP delivered in ChatGPT with EX5, matching MQ5, settings, compile proof, logs, CSVs, manifest and status review.

## Out of scope for v0.1.0

Partial-fill stress, multi-deal aggregation, induced disconnect/restart recovery, rejection/requote stress matrix, execution-mode comparison, volume ladder/slippage curves, latency percentile campaign, shared multi-symbol governor, copy trading, strategy signal wiring and LIVE micro-execution.

## Reusable architecture

STR-01, STR-02 and later strategies should emit a common versioned trade intent. A shared execution/risk layer validates that intent and owns broker routing, order lifecycle, position reconciliation and portfolio-level limits. Strategy modules must not duplicate broker execution.

The no-trade Strategy Tester coverage probe is a parallel historical-data workstream, not a prerequisite for beginning DEMO execution testing. Keep collecting/validating market data during execution testing. Historical coverage remains necessary before accepting historical strategy-performance claims, not before beginning the mechanical order-lifecycle tests.
