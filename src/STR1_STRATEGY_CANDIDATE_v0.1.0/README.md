# STR-01 Strategy Candidate v0.1.0

**Status:** Native MetaEditor compile **PASS**; owner-terminal synthetic probe **PASS — 30/30**; market-data replay and strategy calibration **NOT STARTED**. This remains a research candidate, not a trade-enabled EA.  
**PR:** [#15 — fail-closed tick-momentum strategy candidate](https://github.com/Flux-web3/TickScalper/pull/15), open / draft / unmerged.  
**Base:** PR #14 safety-hardened E0/E1/E2 source stack at `40c740f27326124beb4351157b085d8e835df657`.  
**Strategy:** STR-01 short-horizon tick-momentum continuation.  
**Initial symbol scope:** Exact Tickmill EURUSD and XAUUSD Market Watch symbols; separate instrument parameter sets and evidence.  
**Execution:** None in this module.

## Implemented

The candidate consumes the existing v0.4.2 feature snapshot and explicit per-run market context. It returns:

- `BLOCKED`: an environment, data, session, regime, position, cooldown or configuration gate failed.
- `FLAT_RESULT`: the feature window is valid, but directional thresholds were not met.
- `DIRECTIONAL_CANDIDATE`: BUY or SELL thresholds passed and a deterministic signal identity was generated.
- `INVALID_CONFIG`: required identity or numeric configuration is absent, invalid or uncalibrated.

It reuses the existing `CTickMomentumStrategy` for displacement, persistence, spread and inter-tick gates. The wrapper adds exact broker/instrument/symbol identity; source-run and quote-sequence identity; quote age; connection/synchronization; collector integrity and tick-flag review; session/regime; existing position or pending-intent; cooldown; exact feature-lookback matching; RMS variation; and maximum feature-horizon checks.

The diagnostic score is absolute displacement multiplied by directional persistence. It is **not** a probability, expected return, expected net edge or monetary value.

## Explicitly not implemented / not approved

This is not an executable EA and does not create a `TradeIntent`. It contains no `OrderSend`, `CTrade`, position-management or broker API calls.

A directional candidate remains research output until all three approvals are explicit and independently evidenced:

1. Versioned parameter-set approval.
2. Expected-net-edge model approval using executable Bid/Ask and all applicable costs.
3. Protective-stop and exit-model approval.

Even then, the result is only eligible for central E2 risk review. E2 must independently approve account-level risk; E1 must independently validate and execute any approved request. This module cannot authorise or submit an order.

No thresholds are promoted from the observer's historical placeholders (20-change lookback, 10-tick displacement, 0.65 persistence, 25-tick spread or 15-second gap). Every numeric setting must come from an explicit versioned parameter set. Zero or unset horizon/quote-age limits fail closed.

## Current validation evidence — 20 November 2026

Pull-request CI validated the current PR head `d4176acf218d95c0549cdea80773ac400af3e6e8` in [run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406). The manifest records merge-context commit `6f8263e333c6b5c658b6afe08287dd677c7f6b55`, not the branch-head SHA:

- Candidate Python source-policy tests: **9/9 passed**.
- Existing E1/E2 source-policy tests: **75/75 passed**.
- Native MetaEditor 5.0.0.6327 compiled the E0 harness, E1/E2 no-trade probe and STR-01 candidate synthetic probe: **0 errors / 0 warnings for each target**.
- Build manifest: **15/15 file hashes and byte counts verified**.
- Candidate probe EX5 SHA-256: `712F84FA4E4E98DD2047C914B466FF38B407AAAD7A57C8538C2D331EFB4E14FA`.
- [Build artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438), created 20 November 2026 and due to expire 20 December 2026.

**Owner-terminal verification — 20 November 2026:** the committed logs under `evidence/project-owner/runtime-smoke-test/new submission/` record the candidate probe executing 30 assertions with 30 passed and 0 failed. This is a synthetic component-test PASS, not market replay or broker execution. The exact owner-run EX5 hash and source commit were not submitted, so this result is not cryptographically bound to artifact 14597014438 or the later PR #17 rebuild.

## Current data-quality boundary

The 17 November Tickmill LIVE Raw EURUSD capture contains 3,496 raw/export-matched tick records. Its collector completed without row loss, queue overflow, write failure or disconnect, but the audit retained **69 BID and 1 ASK FLAG_WITHOUT_CHANGE observations**. MQL5 defines those flags as indicating that the corresponding price changed. Those records remain a profile-specific review item; they are not silently rewritten or removed. A capture with unreviewed tick-flag quality cannot generate a directional candidate.

The zero-spread observations were owner-confirmed as expected for the observed Raw account session. This does not remove commission, slippage or other execution costs from the model.

This flag gate is scoped to the exact broker/instrument data profile. Review evidence for Tickmill LIVE EURUSD must not be generalized to Tickmill DEMO or XAUUSD, nor assumed irrelevant there.

## E0 submission — 20 November 2026

The owner submission under `evidence/project-owner/TICKSCALPER DEMO PREFLIGHT/runtime-execution-e0/` records both EURUSD and XAUUSD attached to Tickmill-Demo in `READY_UNARMED` state. Both summary CSVs report `NOT_ARMED_NO_TRADE`, with zero order, deal and position tickets. This clears the unarmed identity/attachment preflight only. It does **not** prove E0 order execution, paired BUY/SELL lifecycle, or E1/E2 runtime acceptance. The attached EX5 hash/source commit is absent, so binary mapping to the latest CI artifact is unverified.

The terminal Journal includes an earlier Tickmill-Live session before the subsequent Tickmill-Demo login. The E0 EA attach/identity records occur after the DEMO login and name Tickmill-Demo / DEMO; do not describe the entire Journal as a DEMO-only session. Account identifiers, IPs and local device paths were redacted from the committed Journal; an account-identifying screenshot was excluded.

## Remaining validation and promotion gates

1. Preserve the 20 November owner-terminal synthetic probe log and obtain the exact owner-run EX5 hash/source commit so the binary provenance can be reconciled.
2. Replay separate Tickmill DEMO EURUSD and XAUUSD quote captures through the candidate. Keep profile identities separate and review tick flags per profile.
3. Freeze versioned provisional parameter sets per instrument; label them experimental until calibrated.
4. Perform chronological signal/outcome analysis, including rejection reasons, trade frequency and signal-to-outcome distributions. Do not report profitability or win probability without executable prices and complete costs.
5. Complete net-edge estimation and protective-stop, invalidation, decay and maximum-hold rules before risk review.
6. Complete E0 paired DEMO BUY/SELL lifecycle and E1/E2 terminal ledger, restart, concurrency and risk-runtime acceptance.
7. Complete E0/E1/E2 runtime gates before any submission-capable integration. The E3 candidate-to-TradeIntent bridge is tracked separately in the Integrated DEMO EA build; its submission switch is hard-disabled.

## Synthetic probe coverage

`MQL5/Scripts/STR1_StrategyCandidate_CompileProbe.mq5` contains synthetic cases for BUY, SELL, FLAT, persistence, stale quote, collector health, tick-flag review, symbol/profile identity, session, volatility regime, open-position/pending-intent, cooldown, spread, inter-tick gap, total horizon, RMS variation, deterministic signal identity, approval boundary and invalid configuration.

These are synthetic component tests. The owner reported 30/30 passing in MT5 on 20 November, but compile or synthetic probe execution does not validate Tickmill feed quality, profitability, broker execution or E1/E2 runtime.

## Hard safety boundary

- DEMO-only trade execution belongs to a later integrated EA and E2 policy, not this module.
- LIVE capture/research remains read-only.
- The candidate module cannot send, modify or close orders.
- No real-account execution is authorised by compilation, a directional candidate, synthetic tests or a positive DEMO result.
