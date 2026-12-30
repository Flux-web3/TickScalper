# Stop-Limit entry: results of the exploratory measurement

Protocol: `PROTOCOL.md`, committed as `d668f5e` before the run. Raw numbers: `results.json`. Evidence level: **offline calculation on old Dukascopy quotes**. Not a backtest of a strategy and not Tickmill evidence.

## Result

- **None of the 12 variants makes money after costs.** All 12 averages are negative; for 6 the whole 95% interval is below zero, for the other 6 it includes zero.
- **The entry has no edge of its own.** A strategy must bring one that is larger than spread and commission.
- **About 43% of the orders fill.** About 68% reach the trigger, and of these more than a third (35% to 38%) never come back to the limit within 300 s.
- **Compared with entering at the trigger, waiting for the return gives no clear gain or loss** here: sometimes better, sometimes worse, all inside the uncertainty.

| Symbol | Side | k | Orders | Filled | Gross ticks per fill (95%) | Net ticks per fill (95%) | Average R | Net, stop market order (95%) |
|---|---|---|---|---|---|---|---|---|
| EURUSD | with | 1 | 1358 | 615 (45%) | -2.6 (-5.6 to 0.7) | -8.6 (-11.6 to -5.3) | -0.29 | -8.4 (-10.7 to -6.3) |
| EURUSD | with | 2 | 1358 | 615 (45%) | -3.9 (-10.6 to 2.8) | -9.9 (-16.6 to -3.2) | -0.14 | -8.4 (-13.6 to -3.5) |
| EURUSD | with | 4 | 1358 | 615 (45%) | -0.8 (-11.9 to 11.0) | -6.8 (-17.9 to 5.0) | -0.05 | -4.9 (-14.6 to 4.6) |
| EURUSD | against | 1 | 1358 | 588 (43%) | -4.4 (-7.3 to -1.8) | -10.4 (-13.3 to -7.8) | -0.31 | -9.8 (-12.6 to -7.4) |
| EURUSD | against | 2 | 1358 | 588 (43%) | -1.7 (-8.2 to 4.8) | -7.7 (-14.2 to -1.2) | -0.12 | -9.3 (-15.2 to -2.8) |
| EURUSD | against | 4 | 1358 | 588 (43%) | 4.2 (-8.9 to 16.6) | -1.8 (-14.9 to 10.6) | -0.02 | -8.8 (-18.0 to 0.2) |
| XAUUSD | with | 1 | 1368 | 569 (42%) | -44.2 (-80.2 to -6.1) | -50.2 (-86.2 to -12.1) | -0.20 | -44.6 (-72.8 to -15.8) |
| XAUUSD | with | 2 | 1368 | 569 (42%) | -55.4 (-125.9 to 24.2) | -61.4 (-131.9 to 18.2) | -0.12 | -53.9 (-113.7 to 9.2) |
| XAUUSD | with | 4 | 1368 | 569 (42%) | -60.4 (-194.2 to 83.8) | -66.4 (-200.2 to 77.8) | -0.04 | -47.3 (-154.2 to 70.4) |
| XAUUSD | against | 1 | 1368 | 588 (43%) | -53.4 (-86.8 to -17.4) | -59.4 (-92.8 to -23.4) | -0.16 | -74.5 (-101.0 to -47.3) |
| XAUUSD | against | 2 | 1368 | 588 (43%) | -23.0 (-106.0 to 68.0) | -29.0 (-112.0 to 62.0) | -0.06 | -65.2 (-128.5 to -5.5) |
| XAUUSD | against | 4 | 1368 | 588 (43%) | -86.6 (-223.5 to 39.7) | -92.6 (-229.5 to 33.7) | -0.06 | -85.5 (-203.0 to 35.1) |

One tick is 0.00001 for EURUSD and 0.01 for XAUUSD. 24 days for each symbol. At k = 4, 104 to 110 of the filled positions were still open at the end of the day and are valued there.

## Mid price in the signal's direction, from the trigger to 300 s later

| Symbol | Side | Filled orders | Triggered, not filled |
|---|---|---|---|
| EURUSD | with | -9.7 (-11.9 to -7.6), n = 615 | 18.0 (15.1 to 20.9), n = 325 |
| EURUSD | against | -10.1 (-12.4 to -8.0), n = 588 | 19.9 (15.5 to 25.1), n = 331 |
| XAUUSD | with | -128.0 (-158.1 to -96.4), n = 569 | 189.2 (157.4 to 220.4), n = 343 |
| XAUUSD | against | -90.6 (-112.3 to -71.0), n = 588 | 188.5 (161.0 to 216.9), n = 360 |

**How to read this.** The orders that miss are the ones where price kept going. That is large, but it is **no discovery**: "came back" and "kept going" are how the two groups are defined, so a purely random price shows the same split. The protocol's sentence that this would show waiting to select the losing cases was too strong. Both groups together move by about zero.

## What it means for decision S3

1. A result measured with market entries does not carry over to this product. For a breakout idea, more than a third of the triggered signals, those that run furthest at first, would be missed.
2. Every candidate must be measured with `model/stop_limit_evaluation.py` or an equal rule, with unfilled orders counted.
3. An idea that *expects* the price to return to a level fits this entry better than one that expects it to run. This is reasoning, not a result.

## Limits

Data already used in earlier studies; eight weeks; three weekdays; 07–17 UTC; another provider's quotes; fills assumed whole and first in the queue; 150 ms assumed; no broker distance rule. Overlapping signals are not independent; the intervals resample days for that reason. Twelve variants were looked at.
