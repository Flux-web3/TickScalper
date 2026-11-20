# STR-01 Strategy Candidate v0.1.0

**Status:** Strategy-candidate implementation in development; native MetaEditor compile and MT5 synthetic execution pending. Not trade-enabled.  
**Base:** PR #14 safety-hardened E0/E1/E2 source stack (40c740f27326124beb4351157b085d8e835df657).  
**Strategy:** STR-01 short-horizon tick-momentum continuation.  
**Initial symbol scope:** Exact Tickmill EURUSD and XAUUSD Market Watch symbols; separate instrument parameter sets and evidence.  
**Execution:** None in this module.

## What this stage implements

The candidate module consumes the existing v0.4.2 feature snapshot and an explicit, per-run market context. It returns one of:

- BLOCKED: environment, market-data, session, regime, position, cooldown or configuration gate failed.
- FLAT_RESULT: the feature window is valid but displacement or persistence is below threshold.
- DIRECTIONAL_CANDIDATE: BUY or SELL thresholds passed and a deterministic signal identity was generated.
- INVALID_CONFIG: required parameter identity or numeric configuration is absent, invalid or uncalibrated.

Its feature gates include:

- midpoint displacement and directional persistence;
- spread in trade ticks;
- maximum adjacent quote gap and total feature-window horizon;
- RMS per-quote midpoint variation;
- quote age, exact symbol/profile identity, connection and synchronization;
- collector integrity, reviewed tick-flag quality, session and volatility-regime eligibility;
- existing-position/pending-intent and cooldown state.

The diagnostic score remains abs(displacement_ticks) multiplied by directional_persistence. It is **not** a probability, expected return, expected net edge or money value.

## Explicitly not implemented / not approved

This candidate is not an executable EA and does not create a TradeIntent. It contains no OrderSend, CTrade, position-management or broker API calls.

A directional candidate is research output only until all three approvals are explicitly set in the supplied parameter set:

1. parameter-set approval;
2. expected-net-edge model approval (after executable Bid/Ask, commission, slippage and other costs);
3. protective-stop and exit-model approval.

Even when those are present, the output only becomes eligible for central E2 risk review. E2 must independently approve the account-level risk policy; E1 must independently validate and execute the request. The module cannot authorize or submit an order.

No thresholds are promoted from the old observer's historical placeholders (20-change lookback, 10-tick displacement, 0.65 persistence, 25-tick spread or 15-second gap). Every numeric setting must be supplied explicitly by a versioned parameter set. A zero/unset horizon or quote-age limit fails closed.

## Current data-quality boundary

The 17 November 2026 Tickmill LIVE Raw EURUSD capture contains 3,496 raw/export-matched tick records. Its collector completed without row loss, queue overflow, write failure or disconnect, but the audit retained **69 BID and 1 ASK FLAG_WITHOUT_CHANGE observations**. MQL5 documents TICK_FLAG_BID and TICK_FLAG_ASK as indicating that the corresponding price changed. Those records therefore remain a profile-specific review item; they are not silently rewritten or removed. A capture with unreviewed tick-flag quality cannot generate a directional candidate. The zero-spread observations were owner-confirmed as expected for the observed Raw account session; they do not remove commission or slippage from the cost model.

This flag gate is scoped to the exact broker/instrument data profile. It can be marked reviewed only after the raw records, collector semantics and a separate profile-matched capture have been reconciled. A Tickmill LIVE finding must not be silently applied to Tickmill DEMO or XAUUSD, nor assumed irrelevant there.

The 20 November owner submission under evidence/project-owner/TICKSCALPER DEMO PREFLIGHT/runtime-execution-e0/ confirms that the E0 harness attached to both EURUSD and XAUUSD on Tickmill-Demo in READY_UNARMED mode. The event and summary CSVs record NOT_ARMED_NO_TRADE, zero order/deal/position tickets and no entry/close lifecycle. This clears the unarmed identity/attachment preflight only; it does not prove E0 order execution.

## Validation plan

1. Native MetaEditor compile for the candidate module and synthetic probe: zero errors and zero warnings.
2. Run the candidate probe inside MT5; require every synthetic assertion to pass.
3. Replay separately captured Tickmill DEMO EURUSD and XAUUSD quote datasets. Keep symbol and environment identities separate.
4. Resolve tick-flag observations for each profile; verify quote ages, feature-window chronology, spread/volatility and collector health.
5. Freeze a versioned provisional parameter set per instrument. Record that values are experimental where not calibrated.
6. Evaluate candidate frequency, direction, rejection reasons and signal-to-outcome distributions chronologically. Do not report profitability or win probability until executable prices and complete costs are included.
7. Complete net-edge estimation and protective-stop/invalidation/decay/maximum-hold rules before risk review.
8. Integrate with E2/E1 only on a separate integration change after the E0 paired BUY/SELL lifecycle and E1/E2 terminal ledger/runtime acceptance have passed.

## Synthetic acceptance probe

MQL5/Scripts/STR1_StrategyCandidate_CompileProbe.mq5 covers BUY, SELL, FLAT, persistence, stale quote, collector health, tick-flag review, symbol/profile identity, session, volatility regime, open-position/pending-intent, cooldown, spread, inter-tick gap, total horizon, RMS variation, deterministic signal identity, approval boundary and invalid configuration.

These tests are synthetic component tests. They do not validate Tickmill quotes, strategy profitability, broker execution, E1/E2 runtime or live trading.

## Hard safety boundary

- DEMO-only trade execution remains a responsibility of the later integration EA and E2 policy, not this module.
- LIVE capture/research remains read-only.
- The candidate module cannot send or modify orders.
- No real-account execution is authorised by compilation, a directional candidate, synthetic tests or a positive demo result.
