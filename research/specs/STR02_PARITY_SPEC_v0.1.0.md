# STR-02 — active v0.1.6 tick-pullback candidate parity specification

**Research version:** 0.1.0  
**Reference implementation:** private dual-strategy DEMO EA v0.1.6, PR #22  
**Research implementation:** offline Python candidate generator in str02.py  
**Trading authority:** none

## 1. Source mapping

The research mirror was derived from the active EA function EvaluateSTR02 in:

src/DUAL_STRATEGY_DEMO_EA_v0.1.0/MQL5/Experts/DualStrategyDemoEA.mq5

The EA's relevant inputs are:

| Input | v0.1.6 value |
|---|---:|
| Lookback changes | 12 |
| Minimum impulse displacement | 6 trade ticks |
| Minimum directional persistence | 0.70 |
| Minimum absolute velocity | 3 ticks/second |
| STR-02 maximum spread | 12 trade ticks |
| Maximum inter-tick gap | 500 ms |
| Maximum feature horizon | 3,000 ms |
| Minimum pullback | 2 trade ticks |
| Maximum pullback | 8 trade ticks |
| Continuation resume | 2 trade ticks |
| Maximum setup age | 3,000 ms |
| Entry-attempt cooldown | 1,000 ms |

The active EA also applies the chart-wide spread ceiling. The research config's max_spread_ticks must therefore be set to the effective minimum of the STR-02 ceiling and the chart-wide ceiling.

## 2. Feature calculation

At each accepted quote, the feature window contains the latest lookback_changes + 1 quote records. Midpoint is calculated as bid + (ask - bid) / 2. Features match the EA's CFeatureEngine calculation:

- displacement: latest midpoint minus oldest midpoint;
- persistence: absolute displacement divided by the sum of absolute per-quote midpoint changes, capped at 1;
- velocity: signed displacement in trade ticks divided by elapsed seconds;
- spread: current quote spread divided by broker trade tick size;
- maximum inter-tick gap: largest adjacent timestamp difference in the window;
- lookback elapsed time: oldest-to-latest timestamp difference.

A zero/non-positive elapsed window is invalid. Trade tick size comes from the broker-specific cost model, not point size or pips.

## 3. Stateful candidate rules

**Arm:** when no setup exists, determine impulse direction from the sign of displacement. Require absolute displacement >= minimum impulse, persistence >= configured minimum, and absolute velocity >= configured minimum. The current midpoint becomes the initial impulse extreme and pullback extreme; the current quote time starts the setup age. Arming does not emit a signal.

**Wait for pullback:** for a BUY setup, update the impulse extreme while price makes a new high. For a SELL setup, update it while price makes a new low. The first retracement must reach the configured minimum. A pullback deeper than the maximum resets the setup.

**Track and resume:** after the first pullback is seen, maintain the counter-directional pullback extreme. BUY continuation is current midpoint minus pullback low; SELL continuation is pullback high minus current midpoint. Emit a candidate when continuation reaches the configured resume threshold, provided total pullback depth remains within the maximum. The candidate belongs to the current quote. The setup resets immediately after a candidate.

**Expire:** a negative setup age or age greater than the maximum setup age resets the setup.

## 4. Quality-gate ordering and state persistence

The EA evaluates feature validity and quote-quality gates before updating the setup state. A quote with excessive spread, inter-tick gap or lookback horizon does not advance or clear a currently armed setup. The next valid quote resumes evaluation, and the setup-age check then uses the current broker quote timestamp.

This ordering is important: dropping a poor-quality tick must not be treated as though the EA had observed and processed it as a valid pullback or continuation event.

## 5. Cooldown and execution boundary

The 1,000 ms STR-02 cooldown is enforced in the EA's entry-attempt path, not by the candidate state machine. The research simulator applies its explicit entry_cooldown_ms when a simulated candidate passes entry quote gates and becomes a simulated entry. It does not reset the cooldown when the position closes. This mirrors the timing of the EA's per-strategy local entry-attempt cooldown more closely than a post-exit cooldown.

The simulator remains a single-position approximation and does not include every shared governor rejection. A candidate is not an accepted trade. The comparison report must retain candidate, entry-rejection, closed-trade and censored-position counts separately.

## 6. Comparison acceptance

STR-02 and STR-03 must use:
- identical broker-specific quote data and symbol tick specification;
- identical chronological split boundaries and embargo;
- identical broker cost snapshots;
- identical replay volume, initial stop, trailing stop, maximum hold and cooldown;
- identical bid/ask, slippage and fee assumptions.

Compare candidate counts and reason patterns, accepted simulated entries, rejected entries, closed trades, censored positions, gross and net PnL, expectancy, net profit factor, MAE/MFE and realized drawdown. Do not select a winner from candidate count or in-sample PnL alone.

## 7. Remaining parity gate

This is a source-derived mirror. It has deterministic unit fixtures but has not yet passed a captured MT5 per-tick golden-trace comparison against the exact v0.1.6 build. Before treating comparative STR-02 output as a decision-grade reference, capture a controlled DEMO trace with quote sequence, source time, feature values, setup armed/reset state, pullback extreme, candidate direction/time and reason codes; replay the same ordered quote records through this module and reconcile every state transition.

Even a perfect candidate-state parity result would not prove fill parity, cost calibration or profitability.