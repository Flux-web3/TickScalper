# STR-01 — Tick-Momentum Continuation Strategy Specification

**Specification:** STR-01 Strategy Specification v0.1.0  
**Status:** Research draft — deterministic framework defined; numeric calibration and profitability validation open  
**Instrument priority:** Tickmill EURUSD quote research using separately labelled DEMO and LIVE captures; XAUUSD requires a separate instrument profile and calibration  
**Execution:** No order execution in this document or the observer source  
**Canonical research baseline:** Short-horizon tick momentum / directional continuation

## 1. Purpose and decision boundary

This document converts the existing STR-01 research hypothesis into an explicit, testable trading-rule framework. It defines the inputs, feature formulas, signal direction, entry gates, executable-price conventions, proposed protective-stop and exit framework, cost model, parameter registry, and acceptance tests.

It does **not** claim that STR-01 is profitable, and it does not authorize live trading. The numeric parameters are intentionally uncalibrated until separately labelled Tickmill DEMO and LIVE quote datasets have been captured, reconciled and evaluated under a frozen research method. DEMO and LIVE datasets must retain their distinct profile identities and must not be silently merged. A parameter with no approved value must block a production or live-enabled configuration; developers must not invent a convenient default.

STR-01 is a strategy module. It must not own broker order-routing code. In the eventual multi-strategy system, it emits a versioned trade intent to the central execution and portfolio-risk layer.

## 2. Core hypothesis

A sufficiently strong, persistent, short-horizon directional price impulse may continue long enough to produce positive expected value after executable spread, commission, adverse slippage, financing where applicable, and other costs.

The strategy is falsified for a tested instrument/profile if its incremental net expectancy fails on chronological out-of-sample data, disappears under realistic cost stress, or depends on a narrow and unstable parameter optimum.

A high win rate, candidate count, signal score, demo equity curve, or a published result from a different venue is not proof of a tradable edge.

## 3. Scope and initial deployment sequence

- Read-only quote-data collection: Tickmill MT5 DEMO and LIVE, explicitly profiled and retained as separate datasets.
- Live-targeted market-data analysis should use the selected LIVE account's quote dataset; DEMO data is not a substitute for the live quote stream.
- Strategy order simulation, protection, rejection, restart and execution-integration tests: Tickmill MT5 DEMO first.
- Initial instrument: the exact Tickmill EURUSD symbol returned by Market Watch; do not assume the symbol is literally `EURUSD`.
- XAUUSD is a second instrument candidate. It requires its own contract metadata, tick-size/value, spread/cost distributions, stop constraints, calibration, replay and release gate.
- Strategy code may share feature definitions, but thresholds, cost inputs, session windows and execution rules are independently versioned per broker profile and symbol.
- No Exness v0.4 runtime or calibration is part of this plan. The completed v0.3 Exness records remain historical evidence only.

## 4. Market data and feature definitions

All decisions use accepted, timestamped Bid/Ask quote records for the configured broker symbol. Mid-price is a feature reference only; it is not an executable price.

For quote record (i):

- (B_i): Bid.
- (A_i): Ask.
- (M_i=(A_i+B_i)/2): midpoint.
- (q): broker-reported trade tick size for the exact symbol.
- (s_i=(A_i-B_i)/q): spread expressed in trade ticks.
- (t_i): broker quote timestamp in milliseconds.

Required features over a frozen window of (N) accepted quote changes:

**Signed displacement**

`D_t=(M_t-M_{t-N})/q`

Positive values indicate upward movement; negative values indicate downward movement.

**Directional persistence**

`P_t=|M_t-M_{t-N}| / sum(|M_j-M_(j-1)|)`

The denominator covers the same accepted window. If total absolute movement is zero, persistence is zero and the signal is FLAT. The value is bounded from zero to one.

**Elapsed-time velocity**

`V_t=(M_t-M_(t-N))/(t_t-t_(t-N))`

The elapsed-time denominator must be positive. Total feature-window duration is `H_t = t_t - t_(t-N)` milliseconds. Event-count lookback, total elapsed feature horizon (`H_t`) and maximum adjacent-record gap are distinct dimensions and must all be logged and gated independently.

**Realised variation**

Use a versioned rolling measure of midpoint changes over the same frozen window. Record the exact estimator, units, window and treatment of duplicate timestamps. Do not switch volatility formulas between training, validation and forward tests.

**Feed and execution context**

Record quote age, inter-record gap, collector/callback health, connection/synchronization state, spread distribution, session label, volatility regime, symbol metadata, broker profile and configuration version. Never interpret one `OnTick()` callback as one underlying market tick; MT5 event coalescing must be accounted for through accepted tick history and separate callback telemetry.

## 5. Directional signal definition

A candidate signal may be generated only after the feature window is fully warmed and all required input records are valid.

- **BUY candidate:** signed displacement is greater than or equal to the calibrated positive threshold, and directional persistence is greater than or equal to its calibrated threshold.
- **SELL candidate:** signed displacement is less than or equal to the negative of the calibrated displacement threshold, and directional persistence is greater than or equal to its calibrated threshold.
- **FLAT:** neither directional condition passes, the movement denominator is zero, the window is incomplete, or the direction cannot be determined.

The BUY and SELL rules are symmetric at specification level. Any intentional asymmetry must be separately justified, versioned and tested; it must not arise from implementation accident.

A directional candidate is not yet an order request. It must pass every gate in Section 6.

## 6. Mandatory entry gates

All gates are conjunctive. Failure of any mandatory gate rejects the candidate with a machine-readable reason.

1. **Environment gate:** any trade-capable STR-01 test build is restricted to the explicitly selected Tickmill DEMO profile until the strategy, execution and risk gates pass. The separate read-only observer may collect Tickmill LIVE quote data, but that LIVE observer profile is not a trade-enabled strategy environment.
2. **Instrument gate:** exact symbol matches the approved instrument profile and its contract metadata is complete and current.
3. **Connection gate:** terminal is connected and the symbol is synchronized; no unresolved reconnect recovery or collector-integrity fault exists.
4. **Quote gate:** latest Bid/Ask are positive, non-crossed, timestamp-valid and within the calibrated quote-age limit.
5. **Window gate:** the accepted feature window is complete and ordered, its total elapsed duration is no greater than calibrated `H_MAX_MS`, and every adjacent-record gap is within `GAP_MAX_MS`.
6. **Spread gate:** current spread and spread-stress ratio are within calibrated limits.
7. **Volatility gate:** realised volatility is inside the empirically supported operating envelope; abnormal conditions are blocked.
8. **Regime/session gate:** configured no-trade periods, rollover, session transitions, maintenance, and operator-entered event blackouts are respected.
9. **Directional gate:** BUY or SELL rule in Section 5 is satisfied.
10. **Net-edge gate:** expected net value after executable-price effects, commission and conservative slippage reserve exceeds the calibrated minimum edge plus safety margin.
11. **Protection gate:** a valid initial protective stop can be calculated and accepted under the broker's stop/freeze constraints. If the required protection cannot be attached or reliably established, do not enter.
12. **Position/intent gate:** no duplicate signal, conflicting position, pending request, unresolved order state or cooldown violation exists for the relevant strategy/symbol.
13. **Portfolio gate:** the central risk governor approves the proposed risk after considering open positions, pending orders, reservations, correlated exposure, daily loss and drawdown limits.

The decision record must include the result and reason for every gate, not only the final BUY/SELL/REJECT label.

## 7. Executable-price and cost model

- A BUY enters at the current Ask and a long exit is evaluated/executed at the Bid.
- A SELL enters at the current Bid and a short exit is evaluated/executed at the Ask.
- Midpoint prices may support features and research labels, but must never substitute for executable entry/exit prices in P&L calculations.
- Calculate account-currency price P&L with broker/symbol-aware calculations such as `OrderCalcProfit()`; model commission, adverse slippage and other charges separately.
- When the calculation already uses executable Bid/Ask entry and exit sides, do not subtract the spread a second time.
- A Tickmill DEMO fill is simulated and cannot establish the live slippage distribution. Carry a conservative, explicit slippage reserve into research and revise it only from documented evidence.

Candidate net edge:

`ExpectedNetValue = ExpectedExecutablePricePnl - CommissionReserve - SlippageReserve - OtherCosts`

The expected executable-price P&L must be estimated from a versioned, chronologically trained conditional outcome model or an explicitly tested rule. Do not treat the raw displacement threshold or a signal score as expected profit or win probability.

## 8. Protective stop and exit framework

Every eventual entry must have an initial protective stop based on a versioned formula and actual broker symbol constraints.

The candidate stop model may combine:
- a volatility-scaled distance;
- a strategy-invalidation boundary;
- broker minimum stop distance plus a validated safety buffer.

The final formula and coefficients are calibration parameters. They must be tested using account-currency loss calculations and adverse gap/slippage scenarios. If the minimum tradable volume exceeds the approved risk budget, reject the trade rather than rounding volume upward.

Candidate exit triggers, evaluated independently:

1. Protective stop reached or protective-stop integrity fails.
2. Strategy invalidation: the original directional thesis no longer holds under the frozen invalidation rule.
3. Momentum decay: the calibrated continuation condition falls below its exit threshold for the required confirmation count or time window.
4. Maximum holding time reached.
5. Portfolio risk governor, daily-loss limit or emergency circuit breaker requires exposure reduction.

A fixed take-profit, trailing stop, break-even adjustment or partial close is **not enabled by default**. Each requires a separate experiment proving net benefit after spread, commissions, slippage and order-modification costs. The complete exit plan must exist before a trade can be enabled.

## 9. Parameter registry — no invented defaults

The following values must be assigned, sourced, versioned and frozen before deterministic replay acceptance. Blank or unapproved values block execution.

| Parameter | Meaning | Current status |
|---|---|---|
| `N_LOOKBACK` | Accepted quote-change lookback | To calibrate |
| `H_MAX_MS` | Maximum elapsed feature horizon | To calibrate |
| `D_MIN` | Minimum absolute signed displacement in trade ticks | To calibrate |
| `P_MIN` | Minimum directional persistence | To calibrate |
| `VOL_MIN / VOL_MAX` | Supported realised-volatility envelope | To calibrate |
| `SPREAD_MAX` | Maximum spread in trade ticks | Tickmill observation required |
| `SPREAD_STRESS_MAX` | Maximum relative spread stress | To calibrate |
| `QUOTE_AGE_MAX_MS` | Maximum age of latest usable quote | To calibrate |
| `GAP_MAX_MS` | Maximum permitted inter-record gap | Tickmill observation required |
| `EDGE_MIN` | Minimum expected net value after costs and reserve | To calibrate |
| `SL_MODEL` | Protective stop model and parameters | To specify and calibrate |
| `DECAY_EXIT` | Momentum decay/invalidation rule | To calibrate |
| `MAX_HOLD_MS` | Maximum permitted holding time | To calibrate |
| `COOLDOWN_MS` | Post-exit re-entry cooldown | To calibrate |
| `RISK_POLICY_ID` | Approved risk budget and loss limits | Owner approval required |

The prior observer's 20-change lookback, 10-tick displacement, 0.65 persistence, 25-tick spread and 15-second gap values are historical engineering placeholders. They are not approved strategy parameters and must not be copied into this registry as defaults.

## 10. Signal and trade-intent contract

Each strategy evaluation emits a structured record containing:

- strategy ID and strategy version;
- symbol, broker profile and instrument-profile version;
- quote timestamp and source sequence/window identifiers;
- feature values, units, thresholds and parameter-set hash;
- direction: BUY, SELL or FLAT;
- market regime and session;
- every entry gate result and rejection reason;
- proposed executable entry side/price;
- proposed protective stop and estimated account-currency risk;
- expected executable-price P&L, commission, slippage reserve and net edge;
- expiry timestamp and cooldown identity;
- deterministic signal ID to prevent duplicate execution.

The strategy module returns an intent only. It does not call `OrderSend()`, `OrderSendAsync()`, `CTrade`, or position-management APIs. A central execution service performs arbitration, shared-risk approval, order preflight, broker submission, transaction reconciliation and position management.

## 11. Research, calibration and falsification protocol

1. Build distinct Tickmill DEMO and LIVE quote datasets with raw accepted quote records, separate callback records, symbol metadata, exact server/account/profile identity, session labels, collector health and source/build provenance. Reconcile each dataset only against history from the same selected account environment.
2. Reconcile observer records against available MT5 historical ticks. Mark incomplete intervals; never silently fill or discard missing records.
3. Segment chronologically into training, validation and an untouched final holdout. Do not randomly shuffle tick time series.
4. Estimate candidate parameters only on training/validation windows. Register every attempted parameter family and failed experiment.
5. Apply walk-forward evaluation and parameter-neighbourhood sensitivity checks. A narrow isolated optimum is a warning.
6. Record the applicable Tickmill DEMO and LIVE spread/commission conditions with exact account type and server metadata. Tickmill states that trading conditions are the same but demo price updates may differ and demo does not reproduce slippage; therefore report quote distributions separately by environment and apply conservative slippage stress. A read-only LIVE capture still does not provide fill or slippage observations.
7. Compare STR-01 against a no-trade baseline and simple reference baselines. Report signal coverage and rejection reasons.
8. Report net expectancy, confidence intervals using dependence-aware methods, average win/loss, tail loss, drawdown, holding time, turnover and results by session, volatility and spread regime.
9. Correct for multiple testing and preserve the untouched holdout until the strategy and parameter set are frozen.
10. Require deterministic replay: the same accepted tick stream, configuration and feature code must produce the same signal decisions.
11. Promotion requires positive out-of-sample net expectancy after costs, robustness across walk-forward folds and parameter neighbourhoods, and no safety-gate failures. A positive demo result alone does not approve live deployment.

## 12. Broker-specific validation and live promotion

- The read-only observer may collect Tickmill DEMO and LIVE quote data. Preserve these as distinct, profile-tagged datasets; the LIVE stream can provide market-data observations from the account environment intended for eventual deployment.
- Tickmill DEMO remains the primary broker-specific environment for strategy order simulation, order-state testing, protective-order testing and early execution integration.
- Confirm the account's exact Tickmill legal entity, server, account type, currency, margin mode, leverage, symbol names, contract metadata, commission and order permissions before creating the profile.
- Where possible, compare DEMO and LIVE captures over matching sessions and symbols, with the exact account product/type recorded. Do not assume the tick sequence is identical.
- Validate order/fill modes, protective stops, stop/freeze levels, minimum/step volume, restart recovery, unknown-order handling, duplicate prevention and risk controls in DEMO.
- Tickmill states that DEMO is simulated, price updates may differ from LIVE, and demo does not reproduce slippage. A read-only LIVE feed is useful for live quote research, but it cannot close the execution-quality gate because this observer submits no orders.
- A controlled minimum-size Tickmill LIVE order-execution pilot is required only after all strategy, broker, execution and risk gates pass. It is separate from the LIVE read-only data observer and is an execution-validation stage, not a promise of profitability.
- Start with EURUSD only. Qualify XAUUSD separately. Do not activate both instruments simultaneously until shared-risk and contention tests pass.
- No live entry can be enabled merely because a compile, demo test, backtest, LIVE quote capture, or paper P&L is positive.

## 13. Current status and next required outputs

**Completed in this draft:** strategy identity, hypothesis, data definitions, directional framework, entry gates, executable-price rules, cost model, candidate exits, parameter registry, signal-intent contract, research controls and broker-promotion gates.

**Still open:** deterministic numeric calibration, conditional expected-move estimator, finalized stop formula, exit decay/holding-time parameters, Tickmill DEMO/LIVE quote datasets, strategy replay, out-of-sample profitability evidence, central execution implementation, native MT5 compile/tests and broker permission confirmation.

**Current decision:** STR-01 remains the sole V1 research baseline. It is not yet production-approved, not yet a frozen executable rule set, and not proven profitable.


## 14. Current MQL5 implementation boundary and regression coverage

The current source tree includes a provisional `CFeatureEngine` and `CTickMomentumStrategy`. Their actual behaviour is narrower than the complete strategy in this specification:

**Implemented feature calculations in `FeatureEngine.mqh`:**

- midpoint displacement over the last (N) accepted quote changes;
- absolute-movement directional persistence, bounded to ([0,1]);
- elapsed-time velocity in trade ticks per second;
- RMS of per-quote midpoint changes, in trade ticks;
- current spread in trade ticks;
- maximum inter-tick timestamp gap, total feature-window elapsed milliseconds and sample size;
- fail-closed handling for invalid tick size, incomplete windows, non-monotonic time, zero elapsed window and non-finite computed features.

**Implemented provisional quality-candidate gates in `TickMomentum.mqh`:**

- valid feature snapshot;
- non-zero displacement direction;
- maximum inter-tick gap;
- maximum total feature-window horizon (`H_MAX_MS`);
- maximum spread;
- minimum absolute displacement;
- minimum directional persistence.

The module emits only `quality_candidate`, a BUY/SELL/FLAT direction label, a reason and a raw score. It validates config/feature inputs, applies a separate maximum total-window horizon gate (`H_MAX_MS`), and only exposes BUY/SELL when all provisional gates pass; rejected setups return FLAT. The horizon limit defaults to zero (uncalibrated), so candidates remain blocked until it is explicitly calibrated. Research-signal evaluation defaults OFF in the observer. The raw score is:

`abs(displacement_ticks) × directional_persistence`

That score is **not** a probability, expected return, expected net edge, money amount or trade instruction. A successful result explicitly carries `QUALITY_CANDIDATE_EDGE_NOT_MODELLED`. It must never be passed directly to an order-routing API.

**Not yet implemented in the current strategy module:**

- quote-age and collector-integrity gates as a complete strategy contract;
- volatility/session/event regime filters;
- a calibrated conditional expected-executable-move estimator;
- commission, adverse-slippage and other cost deductions;
- a minimum expected-net-edge gate;
- protective-stop calculation and broker stop/freeze validation;
- invalidation, momentum-decay and maximum-holding-time exits;
- position/duplicate/cooldown checks and central portfolio-risk approval;
- the versioned trade-intent structure and central execution integration.

These are explicit development gaps, not features implied by the observer telemetry. Until they are implemented and separately tested, STR-01 can only report a provisional directional quality candidate. It cannot open, manage or close a trade.

### Native regression fixtures

The v0.4.1 native MT5 test source now imports the actual feature and strategy modules. Synthetic fixtures cover monotonic feature calculations, movement persistence, spread, velocity, RMS change, maximum inter-tick gap, total feature-window elapsed milliseconds, maximum total-window horizon rejection, incomplete/zero-elapsed windows, BUY/SELL/FLAT outcomes, invalid features, each current strategy threshold gate, invalid config values, rejected-direction FLAT semantics, and inclusive threshold boundaries.

The native-test source currently contains 170 assertion calls across 21 test functions. These are source-authored tests only. They have not been compiled or executed in MetaTrader 5; the next verification gate is still a clean MetaEditor compile followed by the in-terminal synthetic test run.


## Implementation addendum — STR-01 candidate v0.1.0 — 20 November 2026

The separate candidate wrapper is in [PR #15](https://github.com/Flux-web3/TickScalper/pull/15), current head `d4176acf218d95c0549cdea80773ac400af3e6e8`. It reuses the existing `CTickMomentumStrategy` and adds explicit broker/instrument/symbol identity, source-run and quote-sequence identity, quote age, connection/synchronization, collector/tick-flag review, session/regime, position/pending-intent, cooldown, exact lookback and RMS/horizon gates.

Current CI [run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406) passed 9/9 candidate source-policy tests and compiled the synthetic MQL5 probe with 0 errors / 0 warnings using MetaEditor 5.0.0.6327. [Artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438) contains the current probe EX5; SHA-256 `712F84FA4E4E98DD2047C914B466FF38B407AAAD7A57C8538C2D331EFB4E14FA`.

The v0.4.1 native-test paragraph above is version-scoped to that historical source tree; it is not the PR #15 candidate probe. The PR #15 synthetic probe has compiled but has **not** yet been executed inside the owner's terminal. Neither compile nor synthetic component tests constitute strategy-performance or profitability evidence.

The candidate has no TradeIntent, no broker order/position API, no calibrated expected-net-edge model and no approved protective-stop/exit model. It remains research-only.