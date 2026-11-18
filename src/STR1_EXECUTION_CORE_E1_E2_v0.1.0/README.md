# STR-01 Shared Execution Core — E1/E2 v0.1.0

**Status: native MetaEditor build verified — the E1/E2 compile probe generated EX5 with 0 errors and 0 warnings. Native terminal ledger/runtime validation and strategy integration remain pending. No order is authorised by this compile-probe package.**

This branch starts the reusable execution and account-level risk foundation for the TickScalper strategy family.

- **E1 — Execution adapter:** validates a protected price-bounded Request/Instant execution request, submits at most once, preserves uncertain outcomes, validates actual broker fill risk before marking the position visible, and supports an exclusive one-shot close plus flat-history release.
- **E2 — Account risk governor:** maintains account-scoped reservations and one immutable account-wide risk-policy binding, fingerprints each full TradeIntent, calculates pre-trade and post-fill exposure/risk/margin, checks daily account P&L, enforces account/symbol/strategy budgets, and provides persistent marker-file plus ledger HALT/CLEAR controls.

**Hard v0.1 DEMO envelope (not production settings):** EURUSD/XAUUSD symbol families only (broker suffixes allowed); DEMO account only; maximum 0.01 lot per order; maximum two open positions; maximum 4% account-equity margin use. Each owner-supplied risk policy must still provide explicit positive account-currency risk ceilings and cost reserves. The 0.01/2-position/4% caps cannot be relaxed by configuration in v0.1.

The work is deliberately separated from the E0 one-shot Tickmill DEMO harness. No STR strategy is connected to this code yet.

## Source tree

- \`MQL5/Include/STR1/Execution/STR1_ExecutionContracts.mqh\`
- \`MQL5/Include/STR1/Execution/STR1_AccountRiskGovernor.mqh\`
- \`MQL5/Include/STR1/Execution/STR1_ExecutionAdapter.mqh\`
- \`MQL5/Scripts/STR1_ExecutionCore_CompileProbe.mq5\`
- \`tests/test_e1_e2_source_policy.py\`

## E1 — execution adapter

The adapter currently provides:

1. A versioned \`TradeIntent\` / \`RiskDecision\` / \`ExecutionReport\` contract.
2. Re-validation of live quote age, source quote age, spread and entry-price deviation.
3. Broker volume-step, stop-distance, symbol order/filling checks, and strict price-bounded entry mode validation. New entries are refused for Market/Exchange execution modes; Request/Instant execution modes only are permitted in v0.1.
4. A required initial server-side stop in the same market request.
5. FOK-only market entry and close. If FOK is not supported, it refuses to send.
6. \`OrderCheck()\` before \`OrderSend()\`; both the API boolean and check-result retcode are tested.
7. A durable \`SUBMITTED\` reservation event before the single \`OrderSend()\` call.
8. Unknown/partial/connection/timeout outcomes retain the reservation and are never blindly retried.
9. Position confirmation checks exact symbol, Magic Number, direction, stable position identifier, filled volume, initial SL, actual fill-price deviation and post-fill account/strategy risk.
10. A one-shot close of a durably owned position. A durable VISIBLE/verified-UNKNOWN → CLOSING admission is written before OrderCheck/OrderSend, preventing duplicate close submission from another chart. Closing does not require an SL: an owned unprotected position must remain closable for emergency risk reduction, while an SL remains mandatory for entry and post-fill acceptance. Closing is not blocked by the new-entry master-enable toggle.
11. An uncertain close retains CLOSING and cannot be retried blindly. To retry after ambiguity, an operator must explicitly confirm that the exact position ID is still open and no matching order remains using `RestoreVisibleAfterManualCloseReconciliation(...,"CONFIRM_CLOSE_REMAINS_OPEN",...)`. This only restores VISIBLE; it does not send a close.
12. A definitive pre-send/OrderCheck/server rejection can restore VISIBLE only after the original owned position/identifier is re-confirmed.
11. Reservation release only after flat state and matched entry/exit volume are confirmed.

This is a mechanical execution layer, not a strategy. It has no signal generation, grid, martingale, scale-in, re-entry, trailing-stop or portfolio netting logic.

## E2 — account risk governor

The governor currently enforces:

- exact company, server, account login, account currency and account-mode match;
- explicit master-enable policy and a persistent account kill switch;
- unique intent IDs and one active reservation per symbol / Magic Number / account;
- one active position/reservation per symbol in v0.1, avoiding netting/ownership ambiguity;
- per-trade, total-account, per-symbol and per-strategy risk ceilings;
- account-wide margin-use ceiling expressed as a percentage of current equity;
- maximum open-position count;
- broker-day realised deal P&L (profit, commission, swap, fees) plus current account floating P&L against a daily loss limit;
- fail-closed handling for unprotected existing positions, uncomputable stop risk, pending orders, corrupt ledger and unavailable broker calculations.

Volume is rounded down to the broker volume step. If broker minimum volume cannot fit the remaining risk or margin budget, the intent is denied.

### Reservation lifecycle

\`RESERVE → SUBMITTED → UNKNOWN / VISIBLE → CLOSING → RELEASE\`

- A reservation is written and flushed before order submission.
- A confirmed position is reconciled against its reservation using symbol, Magic Number and stable position ID.
- Unknown requests retain their risk reservation and, once a broker position ID is observed, preserve that identifier for recovery/closing.
- A position is not marked VISIBLE until actual-fill stop risk, adverse floating loss, account/symbol/strategy budgets, margin, position count and daily-loss limits are rechecked.
- A definitive pre-send/server rejection can release only after no matching position or order exists.
- A filled trade reservation is released only after the symbol is flat and the position history contains matching entry/exit deals and equal total volume.

## Cross-terminal coordination boundary

The ledger and lock are stored in MT5 \`FILE_COMMON\`. The lock file is opened without \`FILE_SHARE_READ\` or \`FILE_SHARE_WRITE\`, using the platform's exclusive file-access behavior. This coordinates terminals/programs that share the Common Files folder **on the same host**.

It does **not** coordinate separate VPS hosts or computers. Until a central coordination service exists, all instances trading one account must run on a single host with access to the same Common Files folder. Do not deploy duplicate instances across machines and assume this governor coordinates them.

The append-only ledger has a 50,000 unique-intent lifetime cap in v0.1. Reaching it fails closed. Production use needs an archive/compaction design with a verified snapshot and audit-retention policy before approaching that cap.

## Explicit v0.1 limitations

- Market orders only; FOK only. Pending orders are not supported and any account pending order blocks new entries.
- One active position/reservation per symbol. Multiple STRs cannot yet hold separate or netted positions in the same symbol.
- Account-wide open-position risk is computed from each position's server-side SL using \`OrderCalcProfit()\` plus configured cost reserves. Any unprotected or uncomputable position blocks new entries.
- Per-strategy exposure attribution is exact for active reservations; manual/external positions count toward account and symbol totals but cannot be reliably attributed to an STR unless a reservation mapping exists.
- Daily loss is an account-level approximation: broker-day realised deal profit/costs plus current floating account P&L. It is deliberately conservative for positions carried from prior days. It is not yet a persistent intraday equity high-water drawdown model.
- No correlation/factor concentration stress model, persistent equity high-water drawdown, same-symbol multi-strategy netting or cross-VPS coordination is implemented.
- Correlation/concentration stress across USD exposure, currency factors and strategy clusters is not implemented yet.
- A post-fill risk/identity/market-data failure preserves UNKNOWN plus the observed position ID, and persists a HALT marker and ledger HALT event. The emergency close path remains separate and operator controlled.
- No automated portfolio flattening occurs when the kill switch is activated; it blocks new risk. Existing positions remain subject to their server-side stops and the separately approved operator emergency procedure.
- The adapter is not yet wired into STR-01 or STR-02.
- The E0 harness has passed native MetaEditor compile and generated EX5 with 0 errors and 0 warnings. Tickmill-Demo terminal attach/preflight and paired EURUSD/XAUUSD BUY/SELL lifecycle acceptance remain pending. E1/E2 must not be armed or connected to strategy intents before E0 DEMO acceptance and the separate E1/E2 runtime acceptance gates are complete.

## Build and validation

**Latest source-policy and native compile evidence — 18 November 2026:**

- E0 source-policy: **52/52 passed**, [run 44371752520](https://github.com/Flux-web3/TickScalper/actions/runs/44371752520).
- E1/E2 source-policy: **75/75 passed**, [run 44371752627](https://github.com/Flux-web3/TickScalper/actions/runs/44371752627).
- Native MetaEditor / MT5 5.0.0.6324: E0 harness and E1/E2 compile probe each generated EX5 with **0 errors / 0 warnings**, [run 44371752485](https://github.com/Flux-web3/TickScalper/actions/runs/44371752485).
- E0 harness EX5 SHA-256: `94A41EB56D89FD17902EA35E487061C05A45304E72D8F1DA612D0B25A52117AE`.
- E1/E2 compile-probe EX5 SHA-256: `08BC4C612D30E2EA1845085B0D7CECEAC6EBB54F7559FE095F92B7176D82E207`.
- Build package: [artifact 14458124455](https://github.com/Flux-web3/TickScalper/actions/runs/44371752485/artifacts/14458124455). Its 11 manifest file hashes/byte counts were independently recomputed after download and matched. Artifact ZIP SHA-256: `7838f867e35b2ae87919927bb7cfb05959fa1aed37146e3a3a4ede282d992f74`.
- Build-context commit: `53f2ec574b46af5ec3045098e23002a6726b941a`; PR #14 tested head: `6239d55a73633b5aec910ca21ebd18728b1537cb`; PR #13 base: `bde3c6df479e4538346da10088b347725e98bdf5`.
- MetaEditor CLI returned exit code `1` for each single-file compile, which is the expected count of successfully compiled files. The workflow derives success from the compiler log's zero-error/zero-warning Result line and verifies a fresh EX5 exists; it does not require exit code zero. See [MetaEditor integration documentation](https://www.metatrader5.com/en/metaeditor/help/beginning/integration_ide) and [MQL5 moderator clarification](https://www.mql5.com/en/forum/521041).
- PR #14 remains open against PR #13's branch; PR #13 remains open against the E0 branch. Neither is merged into `main`.

### Quote timestamp correction in PR #14

The E1 adapter validates that the source tick has a positive `time_msc`, captures the exact `MqlTick.time_msc` used to construct the market request, and stores it in `STR1_ExecutionReport.request_quote_time_msc` before `OrderCheck()`. The previous whole-second approximation `TimeTradeServer()*1000` has been removed. This makes the request quote reference precise to the feed timestamp; it does not make local OrderSend duration a pure network-latency measurement.

### Native runtime acceptance still outstanding

1. The no-trade compile probe has been compiled, but has **not yet been executed** inside the actual Tickmill-Demo terminal.
2. Run native ledger initialization/replay, malformed/tampered-row handling, restart/crash recovery, and same-host two-chart/two-terminal lock contention.
3. Run risk-boundary, stale-quote, pending-order, missing-stop, HALT/CLEAR, emergency-close and manual-recovery tests.
4. Complete the E0 Tickmill-Demo unarmed preflight/negative matrix and paired EURUSD/XAUUSD BUY/SELL lifecycle before connecting STR-01 or STR-02 trade intents to E1/E2.

The E1/E2 compile probe remains a **no-trade script**. It initializes/validates the ledger and reports account/symbol metadata but does not evaluate a trade intent or send an order. Source-policy tests are regression checks over source text; they are not substitutes for runtime MT5 tests.

## Validation boundary

The current evidence establishes source-policy regression coverage and successful native MQL5 compilation/code generation on a Windows MetaEditor runner. It does not establish broker-connected execution, FILE_COMMON runtime locking/recovery, demo/live execution parity, strategy performance, profitability, or LIVE readiness.

- E1/E2 adapter integration with STR-01: **NOT STARTED**.
- E1/E2 terminal ledger/restart/concurrency tests: **NOT RUN**.
- E0 Tickmill-Demo attach/preflight and paired order lifecycle: **NOT RUN**.
- LIVE execution and community distribution: **NOT APPROVED**.

See [E1/E2 build specification](../../../../docs/EXECUTION_CORE_E1_E2_SPEC_v0.1.0.md).
