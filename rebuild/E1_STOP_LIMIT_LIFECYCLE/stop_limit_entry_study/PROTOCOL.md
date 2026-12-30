# Stop-Limit entry: protocol of one exploratory measurement

Written and committed **before** the first run (30 December 2026).

**Question.** Every earlier study in this project entered at market. The product can
only enter with a Stop-Limit order: price must reach the trigger and then come *back*
to the limit within 300 s. What does this entry itself cost or gain, without any strategy?

**This is not a strategy test.** The signals are a clock. There is no pass or fail, and
no variant may be promoted from it. The data was already used in earlier studies, so any
interesting number is only a hypothesis that needs new data.

| Item | Fixed value |
|---|---|
| Data | Cached Dukascopy quotes, 8 weeks from 2026-10-05, Tuesday–Thursday, 07–17 UTC, EURUSD and XAUUSD. Not Tickmill's quotes |
| Signals | Every 10 minutes from 07:10 to 16:30 UTC, only with 5 full minutes of data before it |
| U | High minus low of the mid price in the 5 minutes before the signal; no signal if U < 4 ticks |
| Side rules | `with` the mid move of those 5 minutes, or `against` it; no signal if the move is 0 |
| Order | Limit = quote at the signal (Buy: ask, Sell: bid). Trigger = 0.25 U beyond it, at least 1 tick |
| Exits | Stop loss and take profit both k × U from the limit, k = 1, 2, 4 |
| Life | 300 s from the signal, the product's maximum |
| Assumptions | 150 ms delay, commission 6 ticks round turn, gaps through the stop paid, no further slippage, no broker minimum distance, full fill at the limit |
| Positions | Each signal is measured alone (positions may overlap); nothing is carried over a day: at the end of a day's data it is valued at the last quote |
| Variants | 2 symbols × 2 side rules × 3 k = 12, all reported |

**Reported for each variant:** orders; share refused, triggered, filled; net and gross
ticks per fill with a 95% interval that resamples whole days; the same signals entered by
a stop *market* order at the trigger (which the product cannot place), for comparison.
**Reported for each symbol and side rule:** the mid move in the signal's direction from the
trigger to 300 s later, for orders that filled and orders that triggered but did not fill.
If filled orders do worse here than unfilled ones, waiting for the return selects the
losing cases. (The two groups are known only afterwards: this explains, it cannot be traded.)

A single interval above zero among 12 is to be expected by chance about one time in four.
Run: `python3 run.py <folder with EURUSD.npz and XAUUSD.npz> > results.json`
