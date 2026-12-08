# TickScalper — current testing and release protocol

**Status date:** 8 December 2026  
**Current build:** PR #19 — private dual-strategy DEMO EA  
**Broker/account:** Tickmill MT5 DEMO, hedging account only  
**Symbols:** exact EURUSD and XAUUSD Market Watch names  
**Allowed now:** installation and no-trade startup checks only

## 1. Verified build

Use only [artifact 16089670739](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174/artifacts/16089670739) from [build run 47884875174](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174).

- Compiled MQL5 source commit: `bd8313b2b3d44dcd81728431854d5f4fa09236bc`
- MetaEditor/MT5: 5.0.0.6380
- Native build: 7/7 targets, 0 errors, 0 warnings
- Package check: 58/58 files
- EA SHA-256: `F029B6628FB508A1C7F9D306C37C11C05D90A9E4ED4C4B293D8AD8514E1C01B3`

A successful build confirms compilation and package checks only. It does not prove safe broker execution, risk behaviour or profitability.

## 2. Current owner check — attach without trading

Follow the [Dual Strategy DEMO EA owner test guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md).

1. Use a dedicated Tickmill-Demo hedging account in one MT5 terminal. Start with no unrelated open positions or pending orders.
2. Install `DualStrategyEA/DualStrategyDemoEA.ex5` in `MQL5/Experts/TickScalper/` and refresh Navigator.
3. Attach one instance to the exact EURUSD chart and one to the exact XAUUSD chart.
4. On both charts set `InpEnableMasterTrading=false`; leave the risk and cost confirmations false; leave `InpTradingStartServerTime=0`; and leave the rebind confirmation blank.
5. Keep MT5 Algo Trading OFF and the EA's **Allow Algo Trading** option unchecked.
6. Check **Toolbox → Experts** on both charts for `TICKSCALPER DUAL DEMO EA v0.1.0 READY` and `master_trading=OFF`.
7. Confirm that no new order, deal or position was created.

Use a different `InpRunId` on each chart. Keep each strategy's Magic Number the same across charts and keep STR-01 and STR-02 Magic Numbers different. Keep shared risk and cost inputs identical on both charts.

Stop on an initialization error, wrong broker/account/symbol, risk-ledger error or any unexpected order/position. Do not edit the shared risk files.

## 3. Daily-loss checks — required before enabling trade entry

The corrected E2 calculation is in the verified build:

- Deposits and credits are excluded from trading P&L.
- Trading results and trading costs are counted.
- Corrections, cancelled trades and unsupported history entries fail closed and require reconciliation.
- Negative floating PnL is added; floating profits cannot offset realised losses.
- Losses on older open positions are included conservatively.
- The shipped default daily-loss limit is 2.00% of equity when the shared risk policy is first bound. The resulting cash threshold stays fixed and does not automatically recalculate at each broker-day change. Cost-reserve inputs default to zero; enter real or conservative account-specific estimates before confirming the cost model.

Before enabling trade entry, test at least: deposits/withdrawals, commissions and fees, positions held over midnight, offsetting open winners and losers, corrected/cancelled history entries, unsupported deal types and broker-day rollover. Verify that the ledger never understates loss or releases risk before positions and costs are reconciled.

These tests and owner-terminal acceptance are still outstanding. Keep master trading OFF until they are reviewed and accepted.

## 4. Remaining DEMO runtime acceptance

After the daily-loss gate passes, obtain separate owner approval for controlled DEMO order tests. Use both chart instances in the same terminal. Test:

1. STR-01 alone on both symbols.
2. STR-02 alone on both symbols.
3. Both strategies together on both symbols.
4. Same-symbol ownership: one strategy must never modify or close the other's position.
5. Broker-side initial SL/TP, fills, close and final flat-history reconciliation.
6. Restart/recovery, duplicate or uncertain order outcomes, account margin/position limits and HALT behaviour.

Do not force all four possible positions to open. A valid denial by the shared risk governor is a successful safety result.

For an approved trade test only, review and confirm the real account costs and risk settings first. Then set both charts to the same strategy switches and shared risk/cost inputs. Set the same `InpTradingStartServerTime` on both charts to a Tickmill server time more than two minutes in the future. This time is only the earliest allowed entry time; it does not initialize or confirm the account risk policy. Enable master trading and MT5 Algo Trading only for the separately approved supervised test.

## 5. Strategy and market-data acceptance

Keep EURUSD and XAUUSD separate. Do not copy contract assumptions or numeric parameters from one to the other.

Before making a performance claim, collect and review exact-profile Tickmill data, replay it chronologically, calibrate each instrument separately, include executable Bid/Ask prices and realistic spread/commission/swap/fee/slippage costs, validate protective exits, and test on untouched out-of-sample periods. The earlier PR #15 30/30 result used EURUSD synthetic fixtures only; it is not a market replay or a PR #19 test.

## 6. Evidence and stop rules

For each startup check, save:

- Complete MT5 Experts log and the EA `.set` file.
- Screenshot of each chart and its Inputs.
- Exact Market Watch symbol, terminal build, Run ID, date/time, source commit and EX5 SHA-256.
- Confirmation that no order, deal or position was created.

For an approved trade test, also save order/deal/position IDs, fill prices, volume, broker-side SL/TP, commission, swaps, fees, slippage and final position state. Keep original evidence private and redact account numbers, personal details and device paths from shared copies. Never upload passwords or investor passwords.

Stop on `UNKNOWN`, `MANUAL_INTERVENTION`, persistent HALT, a missing protective stop, an ownership mismatch or an unreconciled trade. Never retry an order with an uncertain result. The shared risk files are under MT5 Common Files → `Files/TickScalper/SharedRisk`; never edit or delete them manually.

## 7. Release boundary

PR #19 is open, draft and unmerged. No LIVE execution, community distribution, 48-hour pilot or profitability claim is approved. The older PR #18 E3 observer and E0 harness have their own separate procedures and evidence; neither is this trading EA.