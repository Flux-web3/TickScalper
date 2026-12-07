# Dual Strategy DEMO EA — owner test guide

## Current binary status

**Do not install the previous EX5.** Build run 47878669600 compiled source commit `0df1bc26031fc92ab45a7dad6adc5bc8ab94762b`. A subsequent audit corrected STR-02's displacement window and quote-age configuration. The corrected source is at revision `1dd08db6d2a9673e68670776f5619d9df7f65562`; it has not yet passed a fresh native MetaEditor build or artifact/hash verification. Wait for a new artifact explicitly bound to that revision.

## Before you start

Use a dedicated Tickmill-Demo hedging account. Close unrelated positions and pending orders. The EA refuses LIVE, non-Tickmill servers, netting accounts and Strategy Tester.

The master trading switch defaults OFF. Entries require reviewed risk inputs, a confirmed account-currency cost model and the same future Tickmill server-time start on both chart instances.

## Install after the corrected build is verified

1. Download the new build artifact linked from PR #19 only after its source commit matches the audited revision and native build/manifest checks pass.
2. Extract `DualStrategyEA/DualStrategyDemoEA.ex5`.
3. In MT5, choose **File → Open Data Folder**.
4. Copy the EX5 to **MQL5 → Experts → TickScalper**.
5. Refresh Expert Advisors in Navigator.
6. Attach one EA instance to the exact EURUSD Market Watch chart and a second to the exact XAUUSD chart.

## Configure both instances

- Use different `InpRunId` values for the two chart instances.
- Set the same strategy switches on both charts during each test phase.
- Keep STR-01 and STR-02 Magic Numbers different; retain the defaults initially.
- Keep `InpRequestedVolumeLots=0.01` for the first test.
- Keep shared risk limits, spread/quote limits and cost reserves identical on both charts.
- Enter accurate or conservative commission, swap, slippage and other-fee reserves in account currency per lot. Do not confirm unknown costs.
- Review provisional STR-01/STR-02 thresholds, ATR exits, cooldowns and broker-server session hours. Record all changes.
- Set `InpRiskInputsConfirmed=true` and `InpCostModelConfirmed=true` on both charts only after review.
- Set exactly the same `InpTradingStartServerTime` on both charts, at least two minutes in the future according to Tickmill server time.
- Turn MT5 Algo Trading ON. The EA independently checks terminal/account permissions.

Do not change shared risk settings, restart one chart or rebind the account policy after trading starts. Rebind only when all strategy positions, pending orders and reservations are flat/reconciled and the documented confirmation string is supplied.

## Test sequence

Run both chart instances together in every phase; use the same strategy switches on EURUSD and XAUUSD:

1. STR-01 only: STR-01 ON, STR-02 OFF.
2. STR-02 only: STR-01 OFF, STR-02 ON.
3. Both strategies ON.
4. Verify account-wide position, risk, per-symbol, per-strategy, daily-loss and margin limits. Do not force all four positions to open; a valid risk denial is a successful safeguard.

For every phase, use a fresh common future start time. Confirm each strategy can open, protect and close only its own positions on both symbols. A trade refusal may be correct when signal, spread, quote freshness, session, ATR, broker stop distance, risk or execution gates fail.

## Evidence and stop conditions

Save full Experts logs, both chart/input screenshots, terminal build, exact symbols, account type, Run IDs, strategy switches, Magic Numbers, synchronized start time, order/deal/position IDs, fills, volume, server-side SL/TP, costs and final position state. Mask account login and personal information before sharing.

The shared risk ledger is diagnostic only. Never edit/delete its ledger, policy, lock, kill or halt files manually.

Stop and report immediately on UNKNOWN, MANUAL_INTERVENTION, persistent HALT, missing SL, ownership mismatch or an unreconciled trade. Never retry an order with an uncertain outcome. Do not remove an EA while its execution/close state is unresolved.

Private DEMO testing only. No LIVE use, community distribution or profitability claim is approved.
