# TickScalper — current testing and release protocol

**Status:** 8 December 2026  
**Current test stage:** controlled owner DEMO algorithmic trading  
**Account:** dedicated Tickmill-Demo hedging account only  
**Symbols:** exact EURUSD and XAUUSD Market Watch names

## 1. Build gate

Use [CI run 48069014824](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824) and [artifact 16171830994](https://github.com/Flux-web3/TickScalper/actions/runs/48069014824/artifacts/16171830994), built from source commit `982ad369b8d4c73e19dfa7ffb1736d3c754610ea`. Dual EA SHA-256: `6A2503017EFF2ACBCE7249C7960C1ED68C1B4D79D1F5D21F2E058174B95695B1`. MetaEditor/MT5 5.0.0.6380: 7/7 targets, zero errors/warnings; 156 automated tests passed and Windows CryptoAPI signature interop passed. Artifact ZIP SHA-256: `757d7e5425342a94586da38d0efe3040090050f3cedd8494289c7899dbb40c48`. Do not use artifact 16089670739 or any earlier EX5.

A successful native compile and source-policy suite are necessary, but they do not prove broker execution, risk behaviour or profitability.

## 2. Daily-loss setting and saved policy

- InpDailyLossLimitPercent is an editable EA input. Its default is **10.00%**; valid values are greater than 0 and no more than 10.00%.
- The EA converts that percentage into an account-currency limit using account equity when the shared risk policy is bound.
- The saved reference equity and cash threshold persist across EA restarts. The threshold does not automatically recalculate at each broker-day change. Both chart instances synchronise to the same account-wide saved value. This common-file synchronisation is rate-limited to once per server second; the governor still checks the exact policy at each new reservation.
- Changing the percentage after a policy has been bound requires an explicit policy rebind while the account is flat, with no pending orders or active reservations.
- Both chart instances must use the same daily-loss percentage and the same shared risk/cost limits. Different values cause a policy mismatch and block new entries.
- Rebinding requires InpRebindRiskPolicyConfirmation="REBIND_STR1_ACCOUNT_RISK_POLICY". Use the token on one chart only, with master trading OFF and MT5 Algo Trading OFF. Wait for a successful READY log. Leave the token blank on the second chart and clear the token on the first after success. The old policy format also needs one explicit flat-account rebind. Do not manually edit or delete Common Files.

The daily-loss calculation counts trading results and trading costs, excludes deposits/credits and other external cash movements, adds only negative floating PnL, and fails closed on corrected/cancelled or unsupported deal history. Older open losses are included conservatively.

## 3. Trading setup — no separate no-trade acceptance stage

The previous no-trade startup check is skipped as a standalone test. Attach and initialise both EA instances as part of the controlled trading setup, then proceed to actual DEMO order testing. After each attach/restart, STR-02 waits for the next newly completed M1 bar instead of acting on a candle that closed before attachment.

1. Use a dedicated Tickmill-Demo hedging account in one MT5 terminal. Start flat: no unrelated positions or pending orders. Use the exact EURUSD and XAUUSD Market Watch symbols, including suffixes.
2. Install the new PR #19 artifact in MQL5/Experts/TickScalper/. Attach one EA instance to EURUSD and one to XAUUSD in the same terminal/account.
3. On both charts, set InpDailyLossLimitPercent=10.00 (or the chosen value up to 10%), and keep all shared risk/cost inputs identical. Use unique InpRunId values. Keep the two Magic Numbers distinct and consistent across charts.
4. If the saved policy still has the old 2% limit, rebind it using section 2. Keep InpEnableMasterTrading=false while rebinding.
5. Enter actual broker-specific commission, swap, slippage and other-fee reserves. The shipped defaults are zero; zero is not evidence that execution is free. Do not set InpCostModelConfirmed=true until the estimates are checked.
6. Set InpRiskInputsConfirmed=true only after checking the risk inputs. Keep the existing 0.01-lot per-entry cap, 4% margin-use cap and four-position cap.
7. Configure both charts for the same test stage and the same InpTradingStartServerTime, at least two minutes in the future using Tickmill server time. Set InpRebindRiskPolicyConfirmation blank.
8. Set InpEnableMasterTrading=true on both charts. In each EA's properties, check **Allow Algo Trading**. Once both charts show the expected READY state and settings, turn ON MT5's global **Algo Trading** button. Both the terminal permission and the EA permission are required for orders.

If the account is not Tickmill-Demo, is not hedging, the symbols do not match, or risk/cost confirmation is incomplete, stop. The EA must continue to reject LIVE accounts and Strategy Tester.

## 4. Actual order-test sequence

Run the strategies separately first, then together. Use both chart instances with matching strategy switches:

1. **STR-01 alone:** STR-01 ON, STR-02 OFF on both charts. Observe EURUSD and XAUUSD entries, broker-side SL/TP, position ownership, exits and final history.
2. **STR-02 alone:** STR-01 OFF, STR-02 ON on both charts. Repeat the same checks.
3. **Combined:** both strategies ON on both charts. Confirm independent Magic Number ownership and shared account-wide risk limits across both symbols.

Let the EA trade only when its normal strategy signal occurs. Do not force entries, remove stops, manually duplicate an order, or retry an order with an uncertain result. A valid denial from the risk governor is a successful safety result. A period with no qualifying signal is not proof of a failed strategy; record it as no signal.

For every fill, reconcile request, order, deal and position IDs; requested and filled volume; Bid/Ask and fill prices; timestamps; SL/TP; commission, swap, fees and slippage; close reason; and final flat history.

## 5. Run remaining checks alongside DEMO execution

These checks no longer form a separate pre-trading stage. Run the automated/source checks in CI and inspect the relevant evidence during the same controlled DEMO test period:

- Daily-loss accounting: deposits/credits excluded; commission, swap, fees and trading PnL included; open losses counted without offset from floating gains; overnight positions; broker-day rollover; corrections/cancelled/unsupported history fail closed.
- Execution: order-check outcomes, price deviation, partial/uncertain outcomes, duplicate prevention, fill identity and broker-side protective stops.
- Position lifecycle: STR-01/STR-02 same-symbol ownership, close handling, durable cooldown recovery after restart, reservation release and final flat-history reconciliation. The shared policy reference equity must also remain unchanged across restarts.
- Account risk: per-trade, per-symbol, per-strategy, total exposure, margin and four-position limits.
- Research: keep EURUSD and XAUUSD separate; collect exact-profile data, replay chronologically, validate session/threshold/ATR settings, include realistic costs and use untouched out-of-sample data.

Do not deliberately lose 10% of the DEMO account just to trigger the daily-loss stop. Validate threshold arithmetic and edge cases with automated fixtures and ledger review; observe the real account stop if it is naturally reached. The 10% limit is a hard stop, not a loss target.

A critical risk, ownership, stop-loss, ledger or order-reconciliation defect found during parallel testing pauses new entries immediately. Do not continue trading through an UNKNOWN state, a persistent HALT or an unresolved position.

## 6. Evidence and stop rules

For each chart/run, save the complete Experts log, .set file, chart and Inputs screenshots, exact symbol, MT5 build, Run ID, date/time, source commit, EX5 SHA-256, and broker/account mode. For actual trades also save the order/deal/position IDs, fills, volume, broker-side SL/TP, costs, slippage and final position state. Keep originals private and redact account numbers and personal details from shared copies. Never upload passwords or investor passwords.

Stop on UNKNOWN, MANUAL_INTERVENTION, persistent HALT, missing protective stop, ownership mismatch, stale/unavailable quotes, or any trade that cannot be reconciled. Never retry an order with an uncertain result. Keep EA management running while EA-owned positions are open; do not remove the EA or disable Algo Trading while a position or close is unresolved.

## 7. Release boundary

PR #19 remains open, draft and unmerged. This test stage is private owner testing on Tickmill-Demo only. No LIVE execution, community distribution, 48-hour pilot or profitability claim is approved. PR #18 E3 is a separate read-only observer; E0 is a separate older harness. Do not mix their artifacts or evidence with PR #19.