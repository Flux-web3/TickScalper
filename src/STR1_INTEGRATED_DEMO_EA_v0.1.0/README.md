# STR-01 Integrated DEMO EA — E3 bridge v0.1.0

**Build state:** source and synthetic probe added; native MetaEditor compile and Actions evidence pending.  
**Implementation:** strategy-to-E1/E2 contract bridge only.  
**Submission:** hard-disabled in source (STR1_E3_DEMO_SUBMISSION_ENABLED=false).  
**Base:** PR #17 documentation-reconciled candidate/E0/E1/E2 stack.  
**Instrument scope:** Tickmill DEMO EURUSD and XAUUSD families; exact symbol/profile values remain explicit per run.

## Purpose

This is the first E3 integration increment. It maps an already-approved STR-01 directional candidate into the existing versioned STR1_TradeIntent structure. It does not create a second strategy formula, bypass candidate data-quality gates, calculate an untested stop model, or call the risk governor or execution adapter.

The bridge requires a BUY/SELL candidate with the three strategy approvals (parameter set, expected-net-edge model and protective-exit model); exact broker, instrument and symbol profile plus source run/quote identity; current synchronised market context with collector integrity, reviewed tick flags, approved session/regime, clear position state and elapsed cooldown; owner-verified DEMO profile, separately approved risk inputs and explicit cost-model identity; positive Magic Number, volume no greater than 0.01 lots, account-currency risk ceiling, tick-aligned protective stop, optional tick-aligned target, spread limit, quote-age limit and a short-lived intent expiry.

Every mapped TradeIntent is returned as INTENT_PREPARED_HELD. The result retains the candidate signal ID, generated intent ID, cost-model ID and risk-input approval reference for audit.

## Safety and sequencing

This increment does not call CSTR1AccountRiskGovernor.EvaluateAndReserve, CSTR1ExecutionAdapter.SubmitMarketOnce, OrderCheck, OrderSend, or any close/position method. STR1_E3_DemoSubmissionEnabled() is hard-coded false. The probe is synthetic and must never be attached as a trading EA or interpreted as a trade test.

The 20 November owner logs establish E0 unarmed EURUSD/XAUUSD attachment, a 30/30 candidate synthetic MT5 probe, and rejection of already-consumed E0 Run IDs. They do not establish an E0 order/fill/SL/close/History cycle, E1/E2 ledger/restart/concurrency/runtime acceptance, profile-matched DEMO market replay, calibrated expectancy, a validated stop/exit model or owner EX5 binary provenance.

## Files

- MQL5/Include/STR1/Integration/STR1_CandidateTradeIntentBridge.mqh — fail-closed candidate-to-intent mapping.
- MQL5/Scripts/STR1_IntegratedDemo_CompileProbe.mq5 — synthetic BUY/SELL mapping and rejection probe; no broker calls.
- tests/test_integrated_demo_source_policy.py — Python source-policy regression tests.

## Acceptance sequence

1. Pass Python source-policy tests and native MetaEditor compilation with 0 errors / 0 warnings.
2. Run the E3 synthetic probe in the owner MT5 terminal; require all assertions to pass and confirm SUBMISSION DISABLED.
3. Complete E0 negative-preflight matrix and supervised EURUSD/XAUUSD BUY and SELL cycles, including initial server-side SL, order/deal/position identities, close deals and final flat-history reconciliation.
4. Complete E1/E2 owner-terminal tests: no-trade initialization, policy binding, risk boundaries, ledger replay/corruption, restart/crash recovery, same-host contention, duplicate intent, HALT/CLEAR and ambiguous request handling.
5. Replay independent Tickmill DEMO EURUSD and XAUUSD quote captures; reconcile collector integrity, tick flags and historical outcomes per exact profile.
6. Approve frozen parameter sets, executable-side net-edge/cost model and protective-stop/invalidation/decay/maximum-hold model.
7. Only after all preceding gates pass, review a separate change that wires the E2 governor and E1 adapter. Do not unlock submission by changing this build constant or inputs.

## Explicit non-claims

No profitability, win-rate, expected-return or latency claim. No proof of LIVE execution quality from DEMO. No approval for LIVE execution or community distribution.
