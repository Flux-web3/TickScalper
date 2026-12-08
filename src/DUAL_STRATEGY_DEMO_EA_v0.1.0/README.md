# TickScalper Dual Strategy DEMO EA v0.1.0

Private owner-test EA for MetaTrader 5. It contains two independently switchable strategies:

- **STR-01:** tick momentum.
- **STR-02:** session-conditioned momentum using M1 data.

Each strategy has its own Magic Number, cooldown and trade ownership. Both use the shared E1/E2 account-risk and order-handling code.

## Current status — 8 December 2026

The corrected source has passed the native build and package checks. It is **not yet approved for trade-entry testing**.

For now, use the [owner test guide](OWNER_TEST_GUIDE.md) for installation and no-trade startup checks only. Keep `InpEnableMasterTrading=false`, MT5 Algo Trading OFF and **Allow Algo Trading** unchecked.

## Verified build

- Build run: [47884875174](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174)
- Download: [artifact 16089670739](https://github.com/Flux-web3/TickScalper/actions/runs/47884875174/artifacts/16089670739)
- MQL5 source commit: `bd8313b2b3d44dcd81728431854d5f4fa09236bc`
- MetaEditor/MT5: 5.0.0.6380
- Build checks: 7/7 targets, 0 errors, 0 warnings; 58/58 package files verified
- EA SHA-256: `F029B6628FB508A1C7F9D306C37C11C05D90A9E4ED4C4B293D8AD8514E1C01B3`
- ZIP SHA-256: `80b13d6e9f30044f27cd6a0c537ee013d7ae16d46bd976fbd8e5d076886bc9fe`

Use only artifact 16089670739. Earlier EX5 files are superseded. Later commits on the PR branch changed documentation only; they did not change the MQL5 source used for this build.

## Account and safety limits

- Tickmill-Demo server and DEMO account mode only.
- Hedging account only.
- One MT5 terminal/account with separate EURUSD and XAUUSD chart instances.
- Strategy Tester and LIVE accounts are rejected.
- The private login/licence bypass applies only to this owner-test build.
- Maximum requested volume is 0.01 lots per entry; account margin-use cap is 4%; maximum position count is four.
- Strategy thresholds, session hours and ATR exits are provisional.

The E2 daily-loss calculation was corrected before this build: cash deposits/credits do not offset trading losses; corrections/cancelled trades fail closed; only negative floating PnL is added, so open gains cannot offset realised losses. Older open losses are included conservatively. The shipped default daily-loss limit is 2.00% of equity at first policy binding. Its cash threshold then stays fixed and does not automatically recalculate at each broker day. Commission, swap, slippage and other-fee reserves default to zero; enter real or conservative estimates before confirming the cost model.

## What remains unapproved

Owner-terminal daily-loss scenarios, independent STR-01/STR-02 order lifecycles, same-symbol ownership, broker-side SL/TP, close/history reconciliation, restart/recovery and account-wide risk-limit tests remain outstanding. The successful build does not prove trading safety or profitability.

No LIVE use, community distribution or profitability claim is approved.