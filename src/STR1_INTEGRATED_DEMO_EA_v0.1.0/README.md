# STR-01 Integrated DEMO EA — E3 bridge v0.1.0

**Build scope:** STR-01 candidate-to-E1/E2 TradeIntent bridge and compile/probe target. This is not yet a submission-capable trading EA.  
**Submission:** hard-disabled in source (STR1_E3_DEMO_SUBMISSION_ENABLED=false).  
**Base:** PR #17 documentation/evidence-reconciliation branch.  
**Instrument scope:** Tickmill DEMO EURUSD and XAUUSD profiles; exact symbol and profile identifiers remain mandatory per run.

## Purpose

This is the first E3 integration increment. It maps an already-approved STR-01 directional candidate into the existing versioned STR1_TradeIntent structure. It does not create another strategy formula, bypass candidate data-quality gates, invent a stop model, or call the E1 execution adapter or E2 risk governor.

The bridge requires:
- A BUY/SELL candidate with parameter-set, expected-net-edge and protective-exit approvals.
- Exact broker profile, instrument profile, Market Watch symbol and source run/quote identity.
- Connected terminal and a DEMO account, with synchronised symbol, collector integrity, reviewed tick flags, approved session/regime, clear position state and elapsed cooldown.
- Explicit owner-risk input and cost-model references.
- Positive Magic Number, volume no greater than the E1/E2 v0.1 hard ceiling of 0.01 lots, account-currency risk ceiling, tick-aligned protective stop, optional tick-aligned target, spread limit, quote-age limit and a short-lived intent expiry.

The mapped TradeIntent is returned as INTENT_PREPARED_HELD. The result preserves the source signal, broker/instrument/symbol profile, source run and quote sequence, parameter approval, net-edge and exit-model identities, cost-model identity and owner risk-input reference. These references improve auditability; their presence is not a substitute for independent E2 account/policy validation.

## Safety and sequencing

STR1_E3_DEMO_SUBMISSION_ENABLED is a compile-time false. The bridge does not call CSTR1AccountRiskGovernor.EvaluateAndReserve, CSTR1ExecutionAdapter.SubmitMarketOnce, OrderCheck, OrderSend, or any position/close method. The compile probe is a synthetic script and must never be attached as a trading EA or interpreted as a trade test.

The owner-terminal logs submitted on 20 November establish E0 unarmed EURUSD/XAUUSD attachment, a 30/30 candidate synthetic MT5 probe and rejection of reused E0 Run IDs. They do not establish an E0 order/fill/SL/close/History cycle, E1/E2 owner-terminal ledger/restart/concurrency/runtime acceptance, profile-matched DEMO market replay, calibrated expectancy, a validated stop/exit model or owner EX5 binary provenance.

## Files

- MQL5/Include/STR1/Integration/STR1_CandidateTradeIntentBridge.mqh — fail-closed candidate-to-intent mapping.
- MQL5/Scripts/STR1_IntegratedDemo_CompileProbe.mq5 — synthetic BUY/SELL mapping and rejection probe; no broker calls.
- tests/test_integrated_demo_source_policy.py — Python source-policy regression suite.
- STR1_INTEGRATED_DEMO_ACCEPTANCE_MATRIX.md — evidence-based build gate disposition.

## Acceptance sequence

1. Run all Python source-policy regression suites and compile the E0, E1/E2, candidate and E3 probe targets with native MetaEditor at 0 errors / 0 warnings.
2. Run the E3 synthetic probe inside the owner MT5 terminal; require all assertions to pass and confirm SUBMISSION DISABLED. Bind the log to the exact EX5 SHA-256 and source commit.
3. Complete E0 negative-preflight matrix and supervised EURUSD/XAUUSD BUY and SELL cycles, including initial server-side SL, order/deal/position identities, close deals and final flat-history reconciliation.
4. Complete E1/E2 owner-terminal tests: no-trade initialization, policy binding, risk boundaries, ledger replay/corruption, restart/crash recovery, same-host contention, duplicate intent, HALT/CLEAR and ambiguous request handling.
5. Replay independent Tickmill DEMO EURUSD and XAUUSD quote captures; reconcile collector integrity, tick flags and historical outcomes per exact profile.
6. Approve frozen parameter sets, executable-side net-edge/cost model and protective-stop/invalidation/decay/maximum-hold model.
7. Only after all preceding gates pass, review a separate change that wires the E2 governor and E1 adapter. Do not unlock submission by changing this build's compile-time flag or input values.

## Explicit non-claims

No profitability, win-rate, expected-return or latency claim. No proof of LIVE execution quality from DEMO. No approval for LIVE execution or community distribution.
