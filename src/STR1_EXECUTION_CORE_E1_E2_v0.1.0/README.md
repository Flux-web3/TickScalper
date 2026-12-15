# STR-01 Shared Execution Core — E1/E2 v0.1.0

**Status through 20 November:** E1/E2 no-trade compile probe passed MetaEditor 5.0.0.6327 with 0 errors / 0 warnings in PR #15 CI run 44665949406. The current package is artifact 14597014438. The probe has not yet been executed in the owner's MT5 terminal; ledger/runtime acceptance and strategy integration remain pending. No order is authorised by this compile-probe package.

This branch provides the reusable execution adapter and risk governor used by TickScalper. The governor supports both legacy shared-risk clients and independent chart-scoped clients; the Dual Strategy DEMO EA uses chart-scoped mode.

- **E1 — Execution adapter:** validates a protected price-bounded Request/Instant execution request, submits at most once, preserves uncertain outcomes, validates actual broker fill risk before marking the position visible, and supports an exclusive one-shot close plus flat-history release.
- **E2 — Risk governor:** maintains durable reservations, fingerprints each full TradeIntent, calculates pre-trade and post-fill exposure/risk/margin, checks P&L and enforces risk budgets. In chart-scoped mode, each EA instance uses its own ledger, policy binding, loss baseline and persistent HALT/CLEAR markers. Legacy unscoped clients retain the older shared-risk namespace.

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
- chart-scoped mode attributes positions and deal history to the chart's registered strategy magic numbers and durable position identifiers;
- explicit master-enable policy and a persistent account kill switch;
- unique intent IDs and one active reservation per symbol / Magic Number / account;
- one active position/reservation per symbol in v0.1, avoiding netting/ownership ambiguity;
- per-trade, total-account, per-symbol and per-strategy risk ceilings;
- per-chart margin-use ceiling expressed as a percentage of the chart's saved starting equity; each chart independently checks the broker's current free margin;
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

## Chart isolation and storage boundary

In chart-scoped mode, every Chart ID receives its own lock, ledger, policy binding, loss baseline and HALT markers under MT5 \`FILE_COMMON\\TickScalper\\ChartInstances\`. Separate charts do not synchronise positions, PnL, risk budgets or in-flight margin reservations. Each independently reads the broker's current free-margin value; that is a broker fact, not a shared EA reservation.

The older unscoped compatibility mode still uses \`SharedRisk\` paths. Files under \`FILE_COMMON\` are local to one Windows host and are not shared between different VPSs or computers. A 20% loss cap in chart-scoped mode is not combined across charts.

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
- The E0 harness has passed native MetaEditor compile and generated EX5 with 0 errors and 0 warnings. The owner completed unarmed Tickmill-Demo identity/attachment for EURUSD and XAUUSD on 20 Nov; negative preflight and paired BUY/SELL lifecycle acceptance remain pending. E1/E2 must not be armed or connected to strategy intents before the E0 order lifecycle and separate E1/E2 runtime gates are complete.

## Current CI build — 20 November 2026

- [PR #15 CI run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406): E1/E2 source-policy **75/75 PASS**; native MetaEditor 5.0.0.6327 E1/E2 no-trade compile probe **0 errors / 0 warnings**.
- [Artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438); E1/E2 probe EX5 SHA-256: `CD4F0FB50D2C18A07F2714B301101D0B4F5794C5EDB69E2065E50345714F49D1`. All 15 manifest entries were hash/size verified.
- CI compile does not mean the probe ran inside the owner's MT5 terminal.

## Historical build snapshot — 18 November 2026

**Latest combined PR #14 source/build evidence — 18 November 2026:**

- Tested PR #14 code head: `8b42aea0fa255c75772b43b4ea415cb866ff354a`; build-context commit: `ecf4ccafcd4fb6c7b711840dabc4922646bc4a2f`.
- E0 source-policy: **52/52 PASS**, [run 44373681266](https://github.com/Flux-web3/TickScalper/actions/runs/44373681266).
- E1/E2 source-policy: **75/75 PASS**, [run 44373681358](https://github.com/Flux-web3/TickScalper/actions/runs/44373681358).
- Native MetaEditor / MT5 5.0.0.6325: E0 harness and E1/E2 compile probe both generated EX5 with **0 errors / 0 warnings**, [run 44373687489](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489).
- E0 harness EX5 SHA-256: `13042DE711A0D87AF5E7B05266647339A97AA9C82AF356902718A9C285979887`.
- E1/E2 no-trade compile-probe EX5 SHA-256: `3644AB2EDEF2F531237114473170AEBB5A528C84A1E3EB87C9C2FCF3E0AB62E3`.
- [Build artifact 14460626299](https://github.com/Flux-web3/TickScalper/actions/runs/44373687489/artifacts/14460626299); artifact ZIP SHA-256: `cc10305d2d3ba438ff9bcce0d4c686018fef63bf2ba42a3d7dcf878eeb5418ac`. All 11 manifest entries' hashes and byte counts were independently recomputed and matched.
- PR #13 is the shared E1/E2 source branch; PR #14 is the latest safety-hardening layer. Both remain open and unmerged. PR #10 is the original E0 baseline. None is merged into `main`.

MetaEditor returned process exit code `1` for each single-file compile. This is the count of successfully compiled files. The workflow verifies the compiler's `Result: 0 errors, 0 warnings` line and the freshly generated EX5. See [MetaEditor integration documentation](https://www.metatrader5.com/en/metaeditor/help/beginning/integration_ide) and [MQL5 moderator clarification](https://www.mql5.com/en/forum/521041).

### Quote timestamp correction in PR #14

The E1 adapter validates a positive tick millisecond timestamp, preserves the exact `MqlTick.time_msc` used to build the request, and writes it to `STR1_ExecutionReport.request_quote_time_msc` before `OrderCheck()`. It no longer approximates that value with `TimeTradeServer()*1000`. This preserves the feed timestamp used for the request; it does not turn client-side API timing into a pure network-latency measurement.

### Native runtime acceptance still outstanding

1. Run the no-trade E1/E2 compile probe inside the actual Tickmill-Demo terminal, using the exact EURUSD/XAUUSD Market Watch symbols (including suffixes).
2. Verify account identity, ledger initialization and the exact contract/filling/execution metadata.
3. Test ledger replay, malformed/tampered rows, restart/crash recovery, and same-host two-chart/two-terminal lock contention.
4. Test risk boundaries, stale quotes, pending orders, missing stops, HALT/CLEAR, emergency close and manual recovery.
5. Complete E0 unarmed preflight, negative tests and paired EURUSD/XAUUSD BUY/SELL lifecycle before connecting STR-01 or STR-02 trade intents.

The E1/E2 compile probe is a **no-trade script**. It initializes/validates the account-scoped ledger and prints account/symbol metadata; it does not evaluate a TradeIntent, create a reservation or send an order. The current CI compiled it successfully, but the owner-terminal run is still NOT RUN. Source-policy tests are regression checks over source text, not native terminal runtime tests.

## Validation boundary

The current evidence establishes source-policy regression coverage and successful native MQL5 compilation/code generation on a Windows MetaEditor runner. It does not establish broker-connected execution, FILE_COMMON runtime locking/recovery, demo/live execution parity, strategy performance, profitability, or LIVE readiness.

- E1/E2 adapter integration with STR-01: **NOT STARTED**.
- E1/E2 terminal ledger/restart/concurrency tests: **NOT RUN**.
- E0 unarmed Tickmill-Demo identity/attachment: **PASS** for EURUSD and XAUUSD on 20 Nov (no orders/deals/positions); negative tests and paired order lifecycle: **NOT RUN**.
- LIVE execution and community distribution: **NOT APPROVED**.

See [E1/E2 build specification](../../../../docs/EXECUTION_CORE_E1_E2_SPEC_v0.1.0.md).
