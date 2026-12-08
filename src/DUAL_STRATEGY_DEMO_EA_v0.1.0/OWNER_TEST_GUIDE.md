# Dual Strategy DEMO EA — owner test guide

## Current status — 8 December 2026

> **Owner use only.** This EA can place trades if trading is enabled. For now, do only the installation and startup check. Keep the EA master switch OFF, MT5 Algo Trading OFF, and the EA's **Allow Algo Trading** option unchecked. Do not run trade-entry tests yet.

## 1. Verified build

Use only [build artifact 16089670739](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174/artifacts/16089670739) from [successful build run 47884875174](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174).

- MQL5 source commit: `bd8313b2b3d44dcd81728431854d5f4fa09236bc`
- MetaEditor/MT5: 5.0.0.6380
- Native build: 7/7 targets, 0 errors, 0 warnings
- Package verification: 58/58 files
- EA SHA-256: `F029B6628FB508A1C7F9D306C37C11C05D90A9E4ED4C4B293D8AD8514E1C01B3`
- ZIP SHA-256: `80b13d6e9f30044f27cd6a0c537ee013d7ae16d46bd976fbd8e5d076886bc9fe`

The source commit above is the code used for the verified build. Later commits on this branch changed documentation only. Older EX5 files, including artifacts 16085754268 and 16088811563, are superseded. Do not use them.

A successful build proves that the files compiled and the package was checked. It does not prove that orders, stops, risk limits or broker behaviour have passed an MT5 terminal test.

## 2. Account and terminal requirements

Use:

- A dedicated **Tickmill-Demo** account.
- A **hedging** account.
- One MT5 terminal logged into that account.
- The exact EURUSD and XAUUSD symbols shown in Market Watch, including any suffix.
- A flat account with no unrelated open positions or pending orders.

The EA rejects LIVE accounts, non-Tickmill servers, netting accounts and Strategy Tester. Both chart instances must run in the same MT5 terminal and account.

This private owner-test build bypasses the login allowlist and local licence check only for this build. It does not bypass the broker, DEMO, hedging, risk, quote or protective-stop checks. Do not distribute it to community testers.

## 3. Install the EA

1. Download and extract artifact 16089670739.
2. Find `DualStrategyEA/DualStrategyDemoEA.ex5` inside the ZIP.
3. In MT5, choose **File → Open Data Folder**.
4. Open `MQL5 → Experts` and create a folder named `TickScalper` if it does not exist.
5. Copy `DualStrategyDemoEA.ex5` into `MQL5/Experts/TickScalper/`.
6. In MT5 Navigator, right-click **Expert Advisors** and choose **Refresh**.
7. Attach one instance to the exact EURUSD Market Watch chart and another to the exact XAUUSD chart.

## 4. Startup settings — no trading

Set these values on **both** chart instances:

| Input | Startup setting |
|---|---|
| `InpEnableMasterTrading` | `false` |
| `InpEnableSTR01` | `true` (default) |
| `InpEnableSTR02` | `true` (default) |
| `InpRunId` | A different, unique ID on each chart; maximum 40 characters |
| `InpSTR01MagicNumber` | Keep default `8600101` on both charts |
| `InpSTR02MagicNumber` | Keep default `8600201` on both charts |
| `InpRequestedVolumeLots` | Keep default `0.01`; this is not permission to trade |
| `InpRiskInputsConfirmed` | `false` |
| `InpCostModelConfirmed` | `false` |
| `InpTradingStartServerTime` | `0` while master trading is OFF |
| `InpRebindRiskPolicyConfirmation` | Leave blank |

Keep each strategy's Magic Number the same across both charts, and keep the two strategies' Magic Numbers different. These numbers let MT5 and the EA identify which strategy owns each trade.

Leave other inputs at their defaults for this startup check. Keep shared risk, spread, quote-age and cost inputs identical on both charts. The shipped commission, swap, slippage and other-fee reserves start at zero; zero does not mean execution is free. Enter accurate or conservative account-specific cost estimates before confirming the cost model. Strategy thresholds, session hours and ATR-based exits remain provisional.

Keep the main MT5 **Algo Trading** button OFF and **Allow Algo Trading** unchecked. Do not set a future start time while master trading is OFF.

## 5. Confirm that the EA starts

For each chart, open **Toolbox → Experts**. Look for a message beginning:

`TICKSCALPER DUAL DEMO EA v0.1.0 READY`

It should identify the correct symbol and show `master_trading=OFF`.

Stop if initialization fails or the log reports the wrong broker, server, account type, symbol, or a risk-ledger problem. Do not bypass checks or edit the shared risk files. Confirm that no new order, deal or position was created.

## 6. Risk controls and outstanding tests

The build includes a maximum requested volume of 0.01 lots per entry, a 4% account-equity margin-use cap and a four-position cap. These are safeguards, not proof that trading is safe.

The daily-loss calculation was corrected in the source and included in the verified build:

- Deposits, credits and similar cash movements cannot cancel trading losses.
- Trading results and trading costs are included.
- Corrections, cancelled trades and unsupported history entries cause the calculation to stop and require reconciliation.
- Losing open positions are counted. Open profits cannot offset realised losses.
- Losses on positions opened before the current broker day are also included, so the limit may be reached earlier.

**Daily-loss scenario testing and owner-terminal acceptance are still outstanding.** The shipped default daily-loss limit is 2.00% of equity when the shared risk policy is first bound. The resulting cash threshold stays fixed and does not automatically recalculate at each new broker day. Keep master trading OFF until the daily-loss scenarios and the other owner-terminal risk/execution checks have passed and have been accepted.

The shared risk files are stored in MT5's **Common Files** area under `Files/TickScalper/SharedRisk`. This is not the chart terminal's `MQL5/Files` folder. These files are for diagnosis only. Never edit or delete the ledger, policy, lock, kill-switch or halt files manually.

## 7. Future trade tests — blocked until separately approved

Do not enable trading just because both charts start correctly. After daily-loss scenario testing and owner-terminal risk/execution checks are accepted, a separate owner approval is required before any order test.

The planned sequence is:

1. STR-01 only: STR-01 ON and STR-02 OFF on both charts.
2. STR-02 only: STR-01 OFF and STR-02 ON on both charts.
3. Both strategies ON on both charts.
4. Confirm each strategy opens, protects and closes only its own trades and that the shared account limits work across both symbols.

For an approved trade test, both charts must use the same strategy switches and shared risk/cost settings. Set the exact same `InpTradingStartServerTime` on both charts to a Tickmill server time more than two minutes in the future. This is the earliest time new entries may begin; it does not initialize or prove the shared risk policy. Only after the risk and cost inputs are reviewed and approved may the risk/cost confirmations, master switch and MT5 Algo Trading permission be enabled.

## 8. Evidence and stop conditions

For the current no-trade check, save the complete Experts log, each chart's inputs, the exact Market Watch symbol, MT5 build, Run ID, date/time, and confirmation that no order, deal or position was created.

The Experts log may contain the MT5 account login. Keep the original private and redact account numbers and personal details from any shared copy. Never share passwords or investor passwords.

For a later approved order test, also record order/deal/position IDs, fills, volume, broker-side stop-loss/take-profit, commission, swap, fees, slippage and final position state.

Stop and report the run if you see `UNKNOWN`, `MANUAL_INTERVENTION`, a persistent risk HALT, a missing protective stop, an ownership mismatch or a trade you cannot reconcile. Never retry an order with an uncertain result or remove the EA while a trade/close result is unresolved.

**Private DEMO only. LIVE use, community distribution and profitability claims are not approved.**