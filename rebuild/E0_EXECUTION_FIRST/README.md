# TickScalper rebuild — E0 execution-first

**Status: retired since version 1.001. This build cannot send an order.** E0 does not know the risk ledger, the HALT or the run register, so it could bypass them. It still compiles and still reports what an earlier E0 order did. The text below describes the original probe. Compiled E0 1.000 files can still trade: remove them from the terminal (`../E1_STOP_LIMIT_LIFECYCLE/OPERATING_SAFETY.md`, section 1).  
**Branch:** `rebuild/tickscalper-execution-first-2026-12-15`  
**Baseline:** clean branch from `main`; previous PR #24 and v1.1.5 remain historical references.

## Why this starts separately

The previous implementation grew several strategies, chart isolation, pending orders, licences, risk ledgers and management paths before it had a broker-confirmed end-to-end trade on the owner's Tickmill DEMO account. This rebuild reverses that order.

The first deliverable is a deliberately narrow, operator-triggered DEMO execution probe. It has no automated strategy and cannot submit an order by default. It exists to prove the lifecycle from an explicit operator click through server-side protection and broker-history-confirmed closure.

## E0 scope

- One MT5 chart and one exact symbol selected by the owner.
- Tickmill DEMO only; exact company, server, symbol and account currency must be supplied and match byte-for-byte (the current default currency is USD).
- Hedging account only.
- One explicitly enabled, manually triggered test order, one-shot per magic/symbol terminal lock.
- Fixed test volume; hard per-trade loss ceiling of 2% of **current account balance** and a 30% total account-margin ceiling for this probe. This is a probe preflight, not the eventual portfolio governor.
- Mandatory broker-side initial stop. The probe refuses to submit if the owner has not configured a positive stop distance or the broker does not permit it.
- Preflight uses current quote, spread, broker symbol constraints, `OrderCalcProfit`, commission reserve, `OrderCalcMargin`, free-margin budget and `OrderCheck`.
- `OrderSend` return, `TRADE_RETCODE_DONE`, order ticket and request acknowledgement are recorded as submission facts only.
- A fill is recognised only from a broker deal in history, correlated by magic, symbol and order.
- Open protection is recognised only after the actual MT5 position is read and a server-side SL is present.
- Closure is recognised only after broker deal history reconciles entry and exit volume and no matching position remains.
- Any ambiguous outcome, unprotected fill, overfill, partial fill or deviation/risk breach halts further entry. There is no automatic retry.
- A durable event journal records request and broker transaction evidence without account login identifiers.

## Explicitly out of scope

No STR-01/02/03/04/05/16 logic, automated signals, trailing, reversal exit, max-hold close, pending orders, multi-chart operation, licensing, Telegram, live-account path or profitability claim.

## Acceptance gates

See [EXECUTION_CONTRACT.md](EXECUTION_CONTRACT.md). E0 must compile natively, pass model and source-policy tests, and then be installed only on a Tickmill DEMO chart for a single operator-triggered test. The MT5 Trade tab, History tab and event journal must agree. A successful build is not a successful execution test.

## Historical reference

- Previous implementation: [PR #24](https://github.com/Flux-web3/TickScalper/pull/24), open/Draft/unmerged at rebuild start.
- Previous source head: `8816479f606da7f43e71bd56c2afaedcaa01c567`.
- Previous binary: v1.1.5; its compiler and source-policy passes do not establish broker runtime correctness.
- Existing research decision: no studied strategy passed the pre-registered out-of-sample criteria. No strategy is being carried into E0.

Do not install the historical v1.1.5 binary alongside E0.
