# Dual Strategy DEMO EA — owner test guide

## Verified build

- Source commit: `ad68f191bd6c2ccf3b9d78a0713318946d140f5f`.
- Verified native build: [CI run 47884875174](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174), artifact 16089670739.
- Source commit `bd8313b2b3d44dcd81728431854d5f4fa09236bc`; MetaEditor/terminal 5.0.0.6380; 7/7 targets at 0 errors / 0 warnings; 58/58 manifest entries verified.
- Dual EA SHA-256: `F029B6628FB508A1C7F9D306C37C11C05D90A9E4ED4C4B293D8AD8514E1C01B3`.

The older EX5 files from runs 47878669600 and 47883556510 are superseded. Use only the artifact from run 47884875174.

## Mandatory risk hold

A further E2 audit found a daily-loss accounting defect. It has been corrected in source: external cash movements are excluded; corrections/cancelled trades fail closed pending reconciliation; only negative floating PnL is added, so floating gains cannot offset realised losses. This deliberately counts floating losses from older positions and may trigger an earlier halt. The daily-loss currency threshold remains fixed from equity at first policy binding and does not automatically recalculate each broker day.

**Do not enable `InpEnableMasterTrading` or submit trades until the corrected source passes native compilation and adversarial/terminal tests.** Installation/startup checks may be performed on a dedicated DEMO account with master trading OFF.

## Before attaching

Use a dedicated Tickmill-Demo hedging account. Close unrelated positions and pending orders. The EA rejects LIVE, non-Tickmill servers, netting accounts and Strategy Tester.

## Install

1. Download artifact 16088811563 from the successful build run linked above.
2. Extract `DualStrategyEA/DualStrategyDemoEA.ex5`.
3. In MT5, choose **File → Open Data Folder**.
4. Copy the EX5 to **MQL5 → Experts → TickScalper**.
5. Refresh Expert Advisors in Navigator.
6. Attach one EA instance to the exact EURUSD Market Watch chart and a second to the exact XAUUSD chart.
7. Keep `InpEnableMasterTrading=false`. Do not proceed to trade-entry phases until the daily-loss blocker is resolved.

## Configure both instances

- Use different `InpRunId` values for the two chart instances.
- Keep the same strategy switches on both charts during each phase.
- Keep STR-01 and STR-02 Magic Numbers different; retain defaults initially.
- Keep `InpRequestedVolumeLots=0.01` for any future first trade test.
- Keep shared risk limits, spread/quote limits and cost reserves identical on both charts.
- Enter accurate or conservative commission, swap, slippage and other-fee reserves in account currency per lot. Do not confirm unknown costs.
- Review provisional thresholds, ATR exits, cooldowns and broker-server session hours. Record changes.
- Set risk/cost confirmations only after review.
- Set exactly the same `InpTradingStartServerTime` on both charts, at least two minutes in the future according to Tickmill server time.
- Turn MT5 Algo Trading ON only for supervised DEMO startup checks; master trading must remain OFF.

Do not change shared risk settings, restart one chart or rebind the account policy after trading starts. Rebind only when all strategy positions, pending orders and reservations are flat/reconciled and the documented confirmation string is supplied.

## Future trade-test sequence — blocked pending daily-loss fix

After the daily-loss calculation is corrected, rebuilt and accepted:

1. STR-01 only: STR-01 ON, STR-02 OFF on both charts.
2. STR-02 only: STR-01 OFF, STR-02 ON on both charts.
3. Both strategies ON.
4. Verify account-wide position, risk, per-symbol, per-strategy, daily-loss and margin limits. Do not force all four positions to open; a valid risk denial is a successful safeguard.

Use both chart instances together in every phase, with the same strategy switches and a fresh common future start time. Confirm each strategy can open, protect and close only its own positions on both symbols.

## Evidence and stop conditions

Save full Experts logs, both chart/input screenshots, terminal build, exact symbols, account type, Run IDs, strategy switches, Magic Numbers, synchronized start time, order/deal/position IDs, fills, volume, server-side SL/TP, costs and final position state. Mask account login and personal information before sharing.

The shared risk ledger is diagnostic only. Never edit/delete its ledger, policy, lock, kill or halt files manually.

Stop and report immediately on UNKNOWN, MANUAL_INTERVENTION, persistent HALT, missing SL, ownership mismatch or an unreconciled trade. Never retry an order with an uncertain outcome. Do not remove an EA while its execution/close state is unresolved.

Private DEMO only. No LIVE use, community distribution or profitability claim is approved.
