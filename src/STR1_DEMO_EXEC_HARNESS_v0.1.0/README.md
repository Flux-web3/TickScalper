# STR-01 Tickmill DEMO Execution Harness v0.1.0

**Build status:** the PR #15 CI stack compiled the E0 harness with MetaEditor 5.0.0.6327 (0 errors / 0 warnings). The 20 November owner run passed unarmed Tickmill-Demo identity/attachment for EURUSD and XAUUSD. Negative preflight and the broker order lifecycle remain untested. This is a DEMO test harness, not the STR-01 alpha EA or a LIVE-approved build.

The EA is an execution-test harness, not STR-01's alpha strategy. The default `InpArmExecution=false` is the intentional safe starting configuration for metadata/preflight. Arming is a separate one-shot DEMO test action after instrument-specific contract, spread, stop, commission, slippage, risk-budget and margin inputs have been confirmed from the actual Tickmill-Demo terminal. Do not use this harness on LIVE.

A one-shot execution lifecycle test utility. It is not a strategy and is separate from the v0.4.2 read-only observer and PR #9 historical Strategy Tester coverage probe.

## Hard restrictions

- Tickmill DEMO only: exact DEMO account mode, Tickmill company token and exact Tickmill-Demo server. LIVE, CONTEST and Strategy Tester are refused.
- The supported instrument families are EURUSD and XAUUSD (gold). Exact Market Watch symbol is required, including any suffix.
- One market request maximum per unique Run ID. Do not run duplicate harness instances or concurrent writers in one terminal.
- Default arming is OFF. Unarmed metadata preflight needs no Magic Number or trade-risk/cost values. An order requires InpArmExecution=true, a non-zero unique Magic Number, confirmed cost model and InpArmToken=ARM_STR1_DEMO_<RUN_ID>.
- One symbol, one position and one order per run. Run two instances concurrently: EURUSD and XAUUSD. Each requires its own unique Run ID, symbol lock and evidence bundle; an armed run additionally requires a unique non-zero Magic Number. Existing positions or pending orders on that symbol block entry. Failed position/order enumeration now also blocks entry as unknown exposure; EA removal enumerates every position on the chart symbol, including additional hedging-mode positions, and fails to manual intervention if enumeration is incomplete.
- Hard volume ceiling is 0.01 lot. Sizing rounds down to broker volume step.
- Stop exposure is calculated with OrderCalcProfit plus explicit round-turn commission and adverse-slippage reserves. Minimum-volume overflow blocks entry.
- Margin is estimated with OrderCalcMargin; each chart instance is capped at 2.0% of free margin. One EURUSD plus one XAUUSD instance therefore has a combined target ceiling of 4.0% of free margin, leaving headroom below 5%.
- The initial server-side stop is included in the OrderCheck and OrderSend request. The filled position and actual server-side stop must be confirmed before the hold timer starts.
- Market entry requires Fill-or-Kill (FOK). Request/Instant execution modes permit FOK by execution mode; Market/Exchange modes require the explicit SYMBOL_FILLING_FOK flag. If FOK is not permitted, the harness refuses to trade rather than falling back to IOC or RETURN. Unexpected partial fills or remainder orders raise manual intervention.
- One synchronous entry request only. Unknown entry outcomes are reconciled; entry is never retried. Close retries are permitted only for the explicit transient rejections `TRADE_RETCODE_REQUOTE`, `TRADE_RETCODE_PRICE_CHANGED` and `TRADE_RETCODE_PRICE_OFF`, after confirming that no close order is pending. `DONE` is not resent while the position remains visible; the harness allows a 10-second reconciliation window before manual intervention. `DONE_PARTIAL`, `PLACED`, timeout, connection, generic error, unknown outcome and non-transient rejection are not automatically retried. A flat position without a matched exit deal is REVIEW, not PASS. EA removal with any position on the symbol (including an unexpected/unowned Magic Number), any pending order, or an unresolved UNKNOWN/CLOSING request state triggers manual intervention; removing the EA does not resolve an ambiguous broker outcome.
- No strategy signals, re-entry, grid, martingale, averaging, scale-in or trailing. Each EA instance handles one chart symbol only; the supervised two-symbol test uses two independent instances and is not a production portfolio-risk engine.

## Measurements

Exact broker/account/symbol identity; account currency, leverage and margin mode; symbol stops/freeze levels and execution/filling modes; terminal ping reading; quote age and spread preflight; planned stop-loss exposure; planned margin/free-margin share; OrderCheck/OrderSend retcodes; separate OrderCheck and OrderSend call durations; first trade-transaction callback interval; one-second position-poll detection interval (not a precise server fill timestamp); actual volume, entry/exit price, signed adverse/favourable slippage points, commission, swap and realised deal P&L; close attempts.

Client-side timings are not pure network RTT, one-way broker latency or matching-engine latency. Terminal ping is a separate platform-reported measurement. Report them separately and use repeated samples by session.

Leverage is observed, not changed. Margin requirements are calculated from current broker/account/symbol conditions. Leverage does not reduce underlying position risk.

## Latest CI build and owner preflight — 20 November 2026

Current [PR #15 head](https://github.com/Flux-web3/TickScalper/pull/15) `d4176acf218d95c0549cdea80773ac400af3e6e8` passed [CI run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406). MetaEditor 5.0.0.6327 compiled E0, E1/E2 and candidate probes with 0 errors / 0 warnings; E1/E2 source-policy passed 75/75 and candidate source-policy passed 9/9. [Artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438) has 15/15 verified manifest entries. The E0 EX5 in that package has SHA-256 `57F87527B8AD0D18B04DB4FA6CB1B629A17AAC9B9FF7270A8775D66378734DCD`.

The 20 Nov owner run passed unarmed identity/attachment for EURUSD and XAUUSD: both `READY_UNARMED`, `NOT_ARMED_NO_TRADE`, zero order/deal/position tickets. The attached owner EX5 hash/source commit was not recorded, so do not claim it is this CI binary.

## Historical build snapshot — 18 November 2026

- **Latest code-tested PR #14 head:** `8b42aea0fa255c75772b43b4ea415cb866ff354a`.
- **PR #14 build-context commit:** `ecf4ccafcd4fb6c7b711840dabc4922646bc4a2f` (the GitHub Actions merge-context commit used for the native build).
- **PR #13 base/head:** `bde3c6df479e4538346da10088b347725e98bdf5`.
- **E0 source-policy:** **52/52 PASS**, [run 44373681266](https://github.com/Flux-web3/TickScalper/actions/runs/44373681266).
- **E1/E2 source-policy:** **75/75 PASS**, [run 44373681358](https://github.com/Flux-web3/TickScalper/actions/runs/44373681358).
- **Native MetaEditor / MT5 5.0.0.6325:** E0 harness and E1/E2 no-trade compile probe both generated EX5 with **0 errors / 0 warnings**, [run 44373687489](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489).
- E0 EX5 SHA-256: `13042DE711A0D87AF5E7B05266647339A97AA9C82AF356902718A9C285979887`.
- E1/E2 no-trade probe EX5 SHA-256: `3644AB2EDEF2F531237114473170AEBB5A528C84A1E3EB87C9C2FCF3E0AB62E3`.
- [Current build artifact 14460626299](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489/artifacts/14460626299); artifact ZIP SHA-256: `cc10305d2d3ba438ff9bcce0d4c686018fef63bf2ba42a3d7dcf878eeb5418ac`.
- The manifest contains 11 source/binary/log/build-evidence entries. All **11/11 hashes and byte counts** were recomputed after download and matched.
- MetaEditor returned process exit code `1` for each single-file compile. This is its successful-file count; the pass criteria are the compiler log's `Result: 0 errors, 0 warnings` and a newly generated EX5. See [MetaEditor integration documentation](https://www.metatrader5.com/en/metaeditor/help/beginning/integration_ide) and [MQL5 moderator clarification](https://www.mql5.com/en/forum/521041).

### Pull-request stack

- [PR #10 — original E0 harness](https://github.com/Flux-web3/TickScalper/pull/10): open, unmerged; its branch is the original E0 baseline.
- [PR #13 — E1/E2 shared execution and risk core](https://github.com/Flux-web3/TickScalper/pull/13): open, unmerged; stacked on E0.
- PR #14 was the E0/E1 safety-hardening layer at this historical snapshot and remains part of the unmerged stack. For current CI build provenance, use the 20 November PR #15 stack artifact 14597014438 linked above; it does not establish which EX5 was used in the owner's preflight.
- PR #10, #13, #14 and #15 remain open and unmerged. This 18 November artifact is retained as historical build evidence only.

### Still not completed — actual Tickmill terminal required

- Unarmed identity/attachment preflight: **PASS** for EURUSD and XAUUSD (20 Nov only).
- Negative preflight matrix: **NOT RUN**.
- EURUSD/XAUUSD paired BUY and SELL broker lifecycle and position-history reconciliation: **NOT RUN**.
- E1/E2 native terminal ledger/restart/concurrency/risk/HALT runtime tests: **NOT RUN**.
- STR-01 TradeIntent integration, LIVE execution, community distribution and profitability: **NOT APPROVED / NOT PROVEN**.

## Compile and test sequence

1. For current CI compile provenance, use [artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438). It includes the E0 harness, E1/E2 probe, candidate probe, source files, compile logs and 15-entry manifest. It does not retroactively identify the EX5 used in the owner’s 20 Nov preflight.
2. Verify the manifest and record the source revision, MetaEditor build 5.0.0.6327 and the exact EX5 SHA-256 in each owner run. If the hash was not recorded during the run, mark binary provenance UNVERIFIED.
3. Install the E0 EX5 and attach it unarmed on the exact Tickmill-Demo terminal. Keep the terminal Algo Trading switch OFF and leave the EA's Allow Algo Trading permission unchecked.
4. Complete one unarmed metadata preflight on the exact EURUSD Market Watch symbol and another on the exact XAUUSD symbol. Use one Tester ID and separate fresh Run IDs. The unarmed run does not need a Magic Number, arm token, or trading-risk/cost inputs.
5. Verify each run logs `READY_UNARMED`, writes its own events/summary CSVs and creates no order, deal or position. If the company/server/account mode/symbol does not match, stop; do not guess or edit values to bypass the guard.
6. Upload the two CSVs and supporting logs/settings/screenshots to the E0 evidence folder described in [docs/GITHUB_WORKFLOW.md](https://github.com/Flux-web3/TickScalper/blob/audit/final-docs-evidence-reconciliation-2026-11-20/docs/GITHUB_WORKFLOW.md).
7. Do not arm BUY/SELL tests until the owner has reviewed both symbol profiles and approved separate risk, stop, spread, commission, fee, slippage and margin values.

**Important:** a successful compile is not a broker test. This first unarmed step is metadata collection only. It does not authorise an order. Never use this build on LIVE.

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
