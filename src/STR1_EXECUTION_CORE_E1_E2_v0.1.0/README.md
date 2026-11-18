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

**Native compile completed:** the reconciled PR #13 branch was compiled by MetaEditor/MT5 5.0.0.6324 in [GitHub Actions run 44348993515](https://github.com/Flux-web3/TickScalper/actions/runs/44348993515). The E1/E2 compile probe and E0 harness each produced EX5 with 0 errors / 0 warnings. The compile probe remains a no-trade script.

1. The compiled E1/E2 shared include files are in the delivered package under `E1-E2/`. Their SHA-256 values are recorded in the package manifest.
2. The no-trade probe was compiled; it has **not yet been executed** inside a native Tickmill terminal.
3. When approved for a dedicated DEMO runtime check, copy the shared include folder into the terminal's `MQL5/Include/STR1/Execution/` and copy `STR1_ExecutionCore_CompileProbe.ex5` into `MQL5/Scripts/`. Run the probe only as a separate no-trade acceptance step. It initializes/validates the file ledger and prints account identity and exact EURUSD/XAUUSD Market Watch execution/filling/order/contract metadata; it does not evaluate a trade intent or send an order.
4. Complete native ledger replay, malformed/tampered-row handling, restart/crash recovery, same-host two-chart/two-terminal lock contention, risk-boundary, HALT/CLEAR, emergency-close and manual-recovery tests.
5. E0 Tickmill-Demo paired EURUSD/XAUUSD BUY/SELL lifecycle acceptance remains required before any E1/E2 adapter arming or strategy-intent connection.
6. The compiled, hash-bound ZIP is delivered with the GitHub build/evidence references. GitHub remains the canonical source/evidence record.

## Validation state — 18 November 2026

- Python source-policy suite: **74/74 passed**, including the direct no-trade probe regression, in [PR #13 run 44348993449](https://github.com/Flux-web3/TickScalper/actions/runs/44348993449).
- Native MetaEditor build: **PASS — both E0 and E1/E2 compile probes generated EX5 with 0 errors / 0 warnings** in [run 44348993515](https://github.com/Flux-web3/TickScalper/actions/runs/44348993515).
- E0 EX5 SHA-256: `D547A7B6364F96542EC95F717145F34CC2C243A1864DDF81963952F1D0604A08`.
- E1/E2 probe EX5 SHA-256: `D9108518859F66C6B1A109FADB5FFFCAFB7858C60037AAA2C174307930AB36FC`.
- [Compiled artifact 14446713491](https://github.com/Flux-web3/TickScalper/actions/runs/44348993515/artifacts/14446713491) contains the source, shared headers, compiler logs, both EX5 files and verified manifest.
- Current PR #13 head: `45b3560a07b0a8a3c53b511b611fa81d75b7e2d5`; the branch is reconciled with the latest E0 baseline.
- Native compile-probe execution: **NOT RUN**.
- Native ledger replay, restart/crash, multi-chart/terminal lock contention and E1/E2 DEMO execution: **NOT RUN**.
- E0 Tickmill-Demo paired order lifecycle: **NOT RUN**.
- STR-01 / STR-02 integration: **NOT STARTED**.
- LIVE execution and community distribution: **NOT APPROVED**.

See [E1/E2 build specification](../../../../docs/EXECUTION_CORE_E1_E2_SPEC_v0.1.0.md).
