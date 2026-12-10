# STR-03 — Micro-Pullback Continuation

**Status:** research candidate, non-trading  
**Version:** specification 0.1.0  
**Implementation target:** offline deterministic replay only  
**Trading permission:** none

## 1. Hypothesis

After a measurable short-horizon impulse, a shallow counter-directional retracement may resolve through a renewed break of the impulse pivot. STR-03 tests that structure as a distinct candidate rather than treating every small retracement as a continuation entry.

The hypothesis is not an assertion of positive expectancy. It must be tested net of broker-specific costs and against a chronological holdout.

## 2. Distinction from STR-02

STR-02 is the existing tick impulse → bounded pullback in an absolute trade-tick range → fixed resume displacement model.

STR-03 is normalized to the preceding impulse:

- It measures the retracement depth as a fraction of the impulse displacement.
- It requires the retracement to remain on the valid side of the impulse pivot.
- It confirms only on a fresh break beyond that pivot by a configurable buffer.
- It bounds the retracement by quote count and elapsed milliseconds, and applies spread and inter-quote-gap quality gates.

This difference is deliberate. If replay shows that STR-03 is only a parameterized duplicate of STR-02, it must be rejected or redesigned rather than promoted under a new identifier.

## 3. Signal stages

1. **Impulse:** a configurable rolling quote window has directional displacement and directional persistence above configured research thresholds.
2. **Pivot:** the end of that impulse window is the local extreme in the impulse window.
3. **Micro-pullback:** a bounded number of later quotes retrace against the impulse. The retracement depth divided by absolute impulse displacement must be within configured minimum and maximum fractions. The retracement must not already invalidate the pivot.
4. **Continuation:** the current midpoint crosses the pivot by the configured confirmation buffer in the impulse direction.
5. **Quality:** all quotes in the evaluated setup satisfy the configured maximum spread and maximum inter-quote time gap, and the setup is within its elapsed-time limit.

The evaluator emits at most one candidate for a given pivot. It emits a timestamp, source sequence, side, pivot identity, reference midpoint, impulse displacement, pullback fraction and reason code.

## 4. Parameters

All values are explicit experiment configuration, not optimized or broker-independent defaults:

- impulse lookback changes;
- minimum impulse displacement in trade ticks;
- minimum directional persistence;
- minimum and maximum pullback quote count;
- minimum and maximum pullback-depth fraction;
- breakout confirmation buffer in trade ticks;
- maximum setup age in milliseconds;
- maximum spread in trade ticks;
- maximum inter-quote gap in milliseconds.

Trade tick size comes from the captured broker symbol specification. Pips, point size and quote-count proxies must not be substituted for trade tick size.

## 5. Data and execution boundaries

- Use bid/ask quote records and midpoint only for candidate geometry.
- Do not treat quote arrivals, MqlTick volume fields, or flags as executed volume.
- Preserve original within-millisecond record order. Never collapse identical quote records.
- Emit candidates only. No MQL5 order functions, TradeIntent, sizing, or position management are present in the research module.
- Performance replay must later price BUY entries at ask and exits at bid, and SELL entries at bid and exits at ask, with explicit slippage and broker costs. Do not double-count the spread.

## 6. Evaluation and promotion gates

STR-03 must be evaluated on the same Tickmill-specific datasets and cost snapshots as STR-02. Historical data from another broker must remain separately tagged and cannot stand in for Tickmill calibration.

Required later performance evidence includes net expectancy, profit factor, drawdown, trade count, MAE/MFE, holding-time distribution, spread/slippage sensitivity, session breakdown and rejected-signal reasons. Report gross and net results separately. Use chronological train / validation / untouched test partitions with an embargo at least as long as the maximum overlapping feature, label and holding window.

Promotion sequence: research replay → frozen out-of-sample report → non-trading shadow observation → isolated Tickmill-Demo validation → portfolio interaction review → owner approval. No automatic promotion or LIVE enablement is permitted.

## 7. Rejection conditions

Reject or redesign the candidate when any of the following applies:

- it cannot be distinguished from STR-02 under matched evaluation;
- performance depends on incomplete, synthetic or cross-broker cost assumptions;
- gains disappear after spread, commission, fees and slippage;
- results depend on random shuffling, lookahead, overlapping labels or repeated holdout tuning;
- sample size is inadequate or the result is unstable across time periods;
- its interaction with STR-01/02 increases shared exposure or duplicates entries without demonstrable incremental value.