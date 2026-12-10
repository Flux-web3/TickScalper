# STR-01 / STR-02 Tickmill-Demo baseline evidence template

Use one record per chart, symbol, strategy, build and test session. Do not combine EURUSD and XAUUSD results into one aggregate row without retaining the instrument-level observations.

## Identity

- Capture ID:
- UTC start / end:
- Repository branch and exact source commit:
- PR and build artifact name:
- EX5 SHA-256 and manifest source commit:
- MT5 terminal build:
- Broker and exact server:
- Exact Market Watch symbol:
- Account mode: retail hedging confirmation:
- Account identifier: redact in shared evidence; retain only a private owner-side reference.

## Configuration snapshot

Attach the complete .set/input snapshot and SHA-256. Record:
- Chart symbol and timeframe (timeframe must not imply candle-based entries).
- STR-01 enabled / STR-02 enabled.
- Requested lot and per-trade risk.
- Initial Stop Ticks override and resolved effective stop distance.
- Spread, quote-age, deviation and inter-tick quality gates.
- Reversal exit settings.
- Trailing activation, distance, step and maximum hold.
- Shared cost reserve value and confirmation that both chart instances use the same value.
- Shared risk-policy ID and whether the account HALT is latched.

## Broker and market evidence

- Symbol tick size, tick value, contract size, digits and volume grid.
- Stops level, freeze level, execution mode and advertised filling modes.
- Preflight result for each chart.
- Observed spread distribution and maximum spread during the sample.
- Tick export format, source time range, row count and SHA-256.
- Confirmed that source ordering and same-millisecond quote records were preserved.
- Commission, fees, swap and observed slippage evidence with a separate evidence hash.

## Strategy observations

Record STR-01 and STR-02 separately:
- Candidate count by reason code.
- Accepted / rejected intents and exact rejection reasons.
- Entry request, order, deal and stable position identifiers (redact identifiers in shared reports).
- Request time, transaction callback time, position visibility time and observed fill.
- Entry side quote, actual fill, spread and slippage.
- Actual broker-side SL and TP after fill; record that STR-01/02 requested no fixed TP where applicable.
- Trailing modifications, reversal detections, close requests, close fills and maximum-hold exits.
- Partial fills, rejected requests, stale data, timeouts, reconnects or other anomalies.

## End-of-run reconciliation

- Open positions:
- Active/pending orders:
- Broker history coverage:
- Every reservation state and matching position/deal:
- Shared HALT state:
- Reconciliation result:
- Unexplained discrepancy count:
- Evidence files and hashes:

A run with unresolved exposure, incomplete history, an UNKNOWN reservation, mismatched ownership, missing server-side protection or a latched HALT is NOT a successful trading validation. Do not clear the HALT, remove ledger files or re-enable entries to make a test pass.

## Result classification

Choose exactly one:
- NOT RUN — no runtime evidence was captured.
- INCOMPLETE — evidence exists but required lifecycle/reconciliation data is missing.
- FAILED — a specified acceptance criterion was breached.
- PASS — all defined acceptance criteria were demonstrated with exact-build Tickmill-Demo evidence.

Compilation success and a signal on a chart do not constitute a PASS. Never record profitability unless the complete cost model and net-performance report support it.