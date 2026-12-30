# TickScalper E1 Stop-Limit DEMO order-test harness

**Build mode:** manually armed DEMO order-test build. The compiled adapter can submit/cancel/reconcile pending Stop-Limit orders, but the default action is `OBSERVE_ONLY` and manual arming is off.  
**Broker pin:** Tickmill Ltd / Tickmill-Demo / USD / DEMO / RETAIL_HEDGING only.  
**Strategy scope:** no STR-01/STR-02 wiring, no signal generation and no production-EA changes.  
**Live trading:** explicitly unsupported and prohibited.

## 1. What this build does

This is a separate MT5 Expert Advisor for one controlled Stop-Limit lifecycle test on the Tickmill DEMO account. It uses the E1/E2 risk governor, pending-order journal and Stop-Limit adapter.

The source constant `STR1_E1_DEMO_BROKER_ACTIONS_ENABLED` is now `true` in this test branch. That means the adapter's broker-facing code is reachable, not that an order will be sent automatically.

The following inputs remain fail-closed:

- `InpAction=OBSERVE_ONLY` (default).
- `InpExpectedAccountLogin=0` (zero refuses startup).
- `InpHarnessInstanceId=""` (required safe ID).
- `InpArmManualAction=false`.
- `InpOperatorConfirmation=""`.
- `InpEnablePeriodicReconciliation=false`.
- `InpRiskMasterEnabled=false` and all monetary/risk-policy defaults are zero.

The policy's maximum deviation must be above 0 points, because the closing request at the loss cap uses it. In every dialog Enter means No (1.007).

A submit can occur only when the operator deliberately selects `SUBMIT_ONE_PENDING`, supplies the exact account and already-bound risk policy values, turns on the explicit manual arm, enters the exact confirmation phrase, enables periodic reconciliation at 2–5 seconds, and accepts the native MT5 YES/NO confirmation dialog. Rejecting the dialog aborts before risk reservation or a broker request.

**Loss cap (1.005).** The submit confirmation also lets this start close the chart's position when the chart has lost 20% of its starting equity. After a restart the permission must be given again with `STR1_DEMO_PROTECT_CHART` and the phrase `I_APPROVE_CLOSING_AT_THE_20_PERCENT_LOSS_CAP`. This is the only close the harness can send. Details: `../E1_STOP_LIMIT_LIFECYCLE/OPERATING_SAFETY.md` section 7.

**Closed by hand, or filled late (1.006).** The harness does not release the reservation by itself. `STR1_DEMO_RECONCILE_CLOSED_POSITION` does it for one typed trade, with complete broker evidence and a confirmation. It sends nothing and never clears HALT.

**One run.** After a submitting start, no later start on that account can submit.

A cancellation is similarly gated by a separate action, exact cancel phrase and confirmation dialog, and is restricted to the supplied harness-owned journal intent. No Market IOC or market-order fallback exists.

## 2. Mandatory account and terminal requirements

The EA refuses to initialise unless all of the following match:

- Account mode is DEMO.
- Company is exactly `Tickmill Ltd`.
- Server is exactly `Tickmill-Demo`.
- Currency is exactly `USD`.
- Margin mode is `RETAIL_HEDGING`.
- `InpExpectedAccountLogin` equals the actual DEMO account login.
- Terminal is connected and not in Strategy Tester.
- The chart's exact symbol equals `InpSymbol`, and begins with `EURUSD` or `XAUUSD` (broker suffixes are allowed).
- `InpHarnessInstanceId` is a valid safe token.

Read the login from the Tickmill DEMO terminal. Do not send the login or account credentials in chat. The raw login is not written to the Experts log. Use only the separate Tickmill DEMO terminal; never attach this EA to a LIVE account or a production chart.

The account must be completely flat and have no active orders before the first submit. If the account is not flat, the EA refuses submission. Do not close or cancel existing positions/orders just to make the harness pass its preflight.

## 3. Before you set a submit action

### Existing account risk policy — do not invent these values

The EA will not create a policy or silently rebind the existing one. A first binding is made only with `STR1_PolicyBinding_Setup.mq5`, on a DEMO account that STR1 has never used (`../E1_STOP_LIMIT_LIFECYCLE/PERSISTENCE_INTEGRITY.md` section 7). It calculates the same account key and policy fingerprint as the E2 governor and requires an exact match to the existing `STR1POLICY1` binding in the MT5 `FILE_COMMON` directory.

You must enter the exact previously approved values for:

| EA input | Must match |
|---|---|
| `InpRiskPolicyId` | Existing account policy ID |
| `InpRiskMasterEnabled` | Existing value; must be enabled for risk admission |
| `InpPolicyMaxTradeRiskCurrency` | Existing maximum per-trade risk |
| `InpPolicyMaxOrderVolumeLots` | Existing maximum order volume (this harness rejects values above 0.01 lots) |
| `InpPolicyMaxTotalOpenRiskCurrency` | Existing account-wide open-risk ceiling |
| `InpPolicyMaxSymbolOpenRiskCurrency` | Existing symbol risk ceiling |
| `InpPolicyMaxStrategyOpenRiskCurrency` | Existing strategy risk ceiling |
| `InpPolicyMaxMarginUsePercentEquity` | Existing margin ceiling (this harness rejects values above 4%) |
| `InpPolicyMaxDailyLossCurrency` | Existing daily loss limit |
| `InpPolicyMaxOpenPositions` | Existing position limit |
| `InpPolicyCommissionReservePerLot` | Existing commission reserve |
| `InpPolicySwapReservePerLot` | Existing swap reserve |
| `InpPolicySlippageReservePerLot` | Existing slippage reserve |
| `InpPolicyOtherFeeReservePerLot` | Existing other-fee reserve |
| `InpPolicyMaxEntryDeviationPoints` | Existing entry deviation limit |

The binding stores a fingerprint, not a reconstructable copy of the policy fields. If the exact previously bound values are unavailable, stop here. Do not guess, loosen limits or replace the binding. A missing binding or a fingerprint mismatch blocks the test. An active account kill switch/HALT also blocks risk admission; this EA cannot clear it.

The separate v1.1.5 XAUUSD HALT must remain untouched.

### Test-order inputs

- `InpChartRiskId`: fixed name of this chart's loss account (3–40 safe characters), for example `EURUSD_A`. It cannot be changed later.
- `InpRiskPerTradePercent`: the most one trade may lose, in percent of the chart's starting equity. Default 2, which is the policy; another value is accepted and marked as edited in the dialog.
- `InpHarnessInstanceId`: fresh unique ID for this intent (8–40 safe characters). Example format: `DEMO_E1_20261217_A1`. Never reuse an ID for a different order.
- `InpSymbol`: exact Market Watch symbol and matching chart.
- `InpMagicNumber`: dedicated non-zero magic unused by another EA.
- `InpSide`: BUY or SELL.
- `InpRequestedVolume`: the intended DEMO test size; core policy and broker volume-step checks still apply, and the bound maximum cannot exceed 0.01 lots.
- `InpTriggerPrice`, `InpProtectedLimitPrice`: fresh quote-derived prices with correct Stop-Limit geometry and tick-size alignment.
- `InpStopLossPrice`: mandatory protective stop. `InpTakeProfitPrice` is optional (zero disables TP).
- `InpMaxRiskAccountCurrency`: explicit monetary ceiling for this intent; it must fit inside the existing policy.
- `InpMaxSpreadPoints`: maximum permitted current spread.
- `InpMaxQuoteAgeSeconds`: maximum quote age (1–30 seconds).
- `InpPendingLifetimeSeconds`: fixed at 300 seconds; other values are rejected.

Do not reuse the old December 16 quote/price examples. Enter values derived from the current DEMO quote and broker symbol digits when the test is actually configured. The zero defaults intentionally block submission.

## 4. First controlled DEMO submission

First meet every prerequisite in `../E1_STOP_LIMIT_LIFECYCLE/OPERATING_SAFETY.md` section 9.

Only after the exact account and policy inputs are available:

1. Use one isolated Tickmill DEMO terminal. Confirm it displays Tickmill Ltd / Tickmill-Demo / USD / DEMO / Retail Hedging. Keep the original production terminal and the v1.1.5 XAUUSD HALT untouched.
2. Confirm the demo account has zero positions and zero active orders. If not, do not proceed.
3. Attach the harness to one chart only (a second instance on the same account refuses INIT). Do not attach parallel EURUSD and XAUUSD harnesses; the journal and reconciler are account-scoped.
4. Enter the exact login, fresh instance ID, dedicated magic, current quote-derived order prices and all previously bound policy fields.
5. Set `InpAction=OBSERVE_ONLY` first to inspect startup/account/journal output. From 1.003 this creates no ledger or journal; if either is missing, startup is refused. Earlier versions could create empty files, which 1.003 treats as possible lost history. Read the `PERSISTENCE` line: it must say `consistency=CONSISTENT` and `setup_evidence=VALID`. Then run `STR1_DEMO_PREFLIGHT_ONLY` to check the order inputs without any broker call.
6. To make the one DEMO request, change inputs deliberately to:
   - `InpAction=STR1_DEMO_SUBMIT_ONE_PENDING`
   - `InpArmedTestCase` = the approved test, `T4` to `T9`
   - `InpArmedTestApproval=OWNER_APPROVES_<case>_<instance id>`
   - `InpArmManualAction=true`
   - `InpOperatorConfirmation=I_APPROVE_ONE_TICKMILL_DEMO_STOP_LIMIT_ORDER`
   - `InpEnablePeriodicReconciliation=true`
   - `InpReconciliationIntervalSeconds=5` (allowed range 2–5)
7. Recheck the order summary in the native confirmation dialog. Select **Yes** only when symbol, side, volume, trigger, protected limit, SL/TP, max risk, max spread, risk-policy ID and 300-second expiry are all correct. Select **No** to abort.

The EA dispatches the submit once on initialisation; there is no OnTick strategy loop. The existing E2 governor reserves risk, the adapter performs OrderCheck, and only then can the single pending Stop-Limit OrderSend occur. The existing market adapter is not used. Acknowledgement is not proof of activation or fill.

Periodic reconciliation is mandatory for submit and runs every 2–5 seconds. **From harness 1.002 reconciliation never sends a broker request.** After a partial fill it keeps the full reservation, latches HALT and prints that the remainder needs the armed one-shot `CANCEL_ONE_PENDING` action (or it expires at the broker after 300 s). A second harness on the same account now refuses to initialise (exclusive instance lock).

## 5. Cancellation and recovery

To request cancellation manually, reattach/reinitialise the harness with the same account, same `InpHarnessInstanceId`, same symbol and magic as the pending intent, then set:

- `InpAction=STR1_DEMO_CANCEL_ONE_PENDING`
- `InpArmManualAction=true`
- `InpOperatorConfirmation=I_APPROVE_ONE_TICKMILL_DEMO_CANCEL`
- `InpCancelIntentId` to the exact durable intent ID.

The harness verifies that the record belongs to `DEMO_HARNESS` and that symbol/magic match before displaying the confirmation. It reconciles only that intent. A working/activated order or a verified partial-fill remainder may receive one cancel request. An order that the broker still shows after its expiry may also receive one (1.007). Once a cancel is acknowledged, a second request is refused. If the first got no answer, nothing is repeated by itself; a new start with a new dialog may ask again while the broker still shows the order.

A cancel acknowledgement is not proof the order has disappeared. The reservation is released only after terminal broker history, no active order, no matching deal and no matching live position are reconciled. The cancel action does not close or modify positions. If a position is created, inspect its server-side SL/TP and manage any earlier DEMO close manually in MT5; the harness closes only at the 20% loss cap, with one request that is never repeated. After a manual close HALT stays, and the reservation stays until you reconcile it with `RECONCILE_CLOSED_POSITION` (`../E1_STOP_LIMIT_LIFECYCLE/OPERATING_SAFETY.md` section 7).

Ambiguous states retain reservations and latch the persistent HALT. Do not delete journal, ledger, lock, kill-switch or HALT files, and do not attempt to bypass a blocker.

## 6. Operator acceptance evidence

Capture the MT5 **Experts**, **Trade** and **History** tabs with timestamps and the order/deal details visible. The test is not accepted until we can reconcile:

1. Exactly one pending Stop-Limit submission and one durable order ticket.
2. Correct Buy/Sell trigger-to-protected-limit geometry.
3. Stop-Limit activation into a Limit order on the same ticket.
4. Full fill and, separately, a partial-fill case with risk reservation retained and at most one remainder-cancel request.
5. Cancel acknowledgement versus broker-confirmed terminal cancellation.
6. Five-minute expiry and no-fill release based on broker history.
7. Server-side SL/TP present on a filled position and fill price not beyond the protected limit.
8. Restart recovery using the original ticket without duplicate submission.
9. Exit-deal reconciliation by stable position identifier, with no position remaining before reservation release.
10. Persistent HALT across terminal restart and no bypass while exposure/reservations remain.

The first controlled test should be one small DEMO pending order only. Run BUY/SELL and EURUSD/XAUUSD cases sequentially, not concurrently. Do not deliberately seek partial fills or protective-stop hits by exposing the account to unnecessary market risk; these cases need a controlled test plan and separate approval if the first test does not produce them naturally.

## 7. Scope and limits

- This branch enables the broker adapter for **DEMO only**; the runtime account pin still refuses LIVE/real accounts.
- Default action remains `OBSERVE_ONLY`; manual arming defaults false and confirmation defaults blank.
- No STR-01/STR-02 strategy, signal, production EA or Market IOC fallback is connected.
- Positions are never modified, and closed only at the 20% loss cap. No account policy rebind, HALT clear or safety-file deletion is implemented.
- One harness instance per account at a time. Each new submit needs a fresh intent ID and a fresh DEMO account.
- Native compilation and source-policy tests do not establish broker-side execution acceptance.

## 8. Verified build evidence

### Harness 1.007, 1.006, 1.005 and 1.004 (corrections before a DEMO test)
- What changed and what is still missing: `../E1_STOP_LIMIT_LIFECYCLE/RELEASE_NOTES.md` and `OPERATING_SAFETY.md` there.

### Harness 1.003 (persistence integrity)
- See the pull request description for the commit, test counts and CI run. Behaviour: `../E1_STOP_LIMIT_LIFECYCLE/PERSISTENCE_INTEGRITY.md`.

### Harness 1.002 (2026-12-29 hardening)
- Local (not CI): deterministic suite of 217 tests passed, covering the original 161 plus 39 lifecycle model and 17 hardening source-policy tests.
- Native MetaEditor 5.0.0.6410 (Wine, local): both the lifecycle probe and the harness report **0 errors / 0 warnings**. Exit code 1 for each; that is MetaEditor's success code (see `../E1_STOP_LIMIT_LIFECYCLE/LIFECYCLE_AUDIT_2026-12-29.md`). The hashes for the final commit are in the PR description.
- CI at `0389b5e`: run 52551423968, 241 Python tests passed, harness compiled with 0 errors and 0 warnings, fault script 72 of 72.

### Harness 1.001 (PR #32) — CI evidence

The final MQL5 source revision was compiled in workflow run [#56](https://github.com/Flux-web3/TickScalper/actions/runs/49953091582) on 2026-12-17. Final PR head: `79782ec1e7527c5b083e871049c59fcd62895c3b`.

- Source-policy suite: **161 tests passed** (existing E1/E2, Stop-Limit lifecycle and DEMO harness policy tests).
- Native MetaEditor lifecycle compile probe: **0 errors / 0 warnings**, EX5 generated (7,810 bytes).
- Native MetaEditor DEMO order-test harness: **0 errors / 0 warnings**, EX5 generated (194,320 bytes).
- Both source-policy and native MetaEditor jobs succeeded.
- The compile verdict inspected from the archive reports `Runtime broker-action source gate: true`.
- Artifact: [TickScalper-E1-StopLimit-Lifecycle](https://github.com/Flux-web3/TickScalper/actions/runs/49953091582/artifacts/17068589860), SHA-256 `97293b688f1aad18016211b4c6101a5ec5190db0ce9f5aeb3d92c44147f790a4`, 524,557 bytes.
- Harness MQ5 source SHA-256: `574107A549F1E881A6EA78C10D5745555698D7E59C0D8425F204E7C9FEDFC506`.
- Harness EX5 SHA-256: `FF9B1296956B6850B91110FE4E779CB0166DE89A07E8B55A7045C6530484897B`.

MetaEditor returned process exit code 1 in the Windows CI runner, as it does for the established compile probe. The accepted compiler verdict is from each native compiler transcript (`Result: 0 errors, 0 warnings`) and confirmation that the generated EX5 exists. The actual source and binary hashes are recorded in the packaged manifest.

This workflow did not connect to Tickmill and did not place, cancel or modify any broker order. Compilation and source tests are not broker-side lifecycle acceptance.

For each delivered ZIP, the `demo-harness-compile-verdict.txt` and `manifest-sha256.txt` inside that exact archive are authoritative for the EX5 binary hash. MetaEditor can emit different EX5 hashes across independent builds even when the MQ5 source is unchanged. Never mix a binary from one run with another run's manifest.

## 9. Approval boundary

This is an explicitly armed **Tickmill DEMO test build**, not a production release. No LIVE account or production EA use is authorised. Keep the PR Draft and unmerged pending code review and successful CI. Do not treat OrderCheck or compilation as proof of broker lifecycle correctness.
