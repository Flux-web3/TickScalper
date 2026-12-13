# STR1/STR2 seconds-horizon strategy study: pre-registration

Written **before** any candidate was evaluated on the study data (2026-12-13). Changes after results are seen must be recorded as amendments with a reason. They must never replace this text.

## Question

Which tick-driven, seconds-duration strategy families, available through Tickmill MT5 bid/ask quotes, show a net edge after realistic costs that survives out-of-sample testing? Should the existing STR1 (tick impulse) and STR2 (impulse–pullback–continuation) be retained, improved or replaced?

## Data

- **Source.** Dukascopy historical bid/ask tick feed (`datafeed.dukascopy.com`, public). It is a different liquidity venue from Tickmill, so quote frequency and spread differ. Results are a proxy for Tickmill conditions, not a measurement of them.
- **Instruments.** EURUSD and XAUUSD.
- **Period.** 2026-10-05 to 2026-11-27: 8 weeks, Tuesday–Thursday, 07:00–17:59 UTC (London and New York liquid hours). The sample is restricted because the source rate-limits downloads. Asian, Monday and Friday sessions are **not** covered.
- **Volume fields.** Only bid, ask and time are used. Dukascopy's volume fields are discarded because Tickmill MT5 FX/metal quotes do not supply comparable volume.

## Execution and cost model (base case)

- **Fills.** Entries fill at ask (buy) or bid (sell) of the first quote at or after `signal_time + latency`. Base latency is 150 ms (London VPS). The stress case uses 400 ms.
- **EA-side exits.** Time, thesis-expiry and reversal exits also pay the latency, then fill at bid/ask.
- **Server-side stops.** Initial and trailing stops fill at the first quote that crosses the stop. A gap fills at that quote's price, not at the stop price.
- **Commission.** Tickmill Raw: USD 3 per lot per side, from Tickmill's published account conditions. That is 6 trade ticks per round turn for both EURUSD (tick 0.00001, lot 100,000) and XAUUSD (tick 0.01, lot 100 oz).
- **Stress slippage.** An extra 1 trade tick per side for EURUSD and 5 for XAUUSD.
- **Swap.** Not applicable: holding periods are seconds and no position crosses a rollover.
- **Partial fills and rejections.** Not modelled. The simulator assumes full fills, which is optimistic. This is a stated limitation.

## Splits

| Weeks | Role |
|---|---|
| 1–4 (Oct 5 – Oct 30) | Train: parameter selection |
| 5–6 (Nov 2 – Nov 13) | Validation: limited selection between the best train configurations |
| 7–8 (Nov 16 – Nov 27) | Holdout test: touched once, after the configuration is frozen |

Walk-forward: select on 4 preceding weeks, then test the next week, for weeks 5, 6, 7 and 8.

## Candidate families

1. `S1_EXISTING`: the current STR1 with EA logic and defaults.
2. `S2_EXISTING`: the current STR2 with EA logic and defaults.
3. `MOM_VOL`: volatility-normalised time-window momentum, trading with the move.
4. `MR_VOL`: the same trigger, fading the move (mean reversion after a dislocation).
5. `LEADLAG`: a USD shock seen in one instrument, traded in the other.
6. `PULLBACK_VOL`: a volatility-normalised version of STR2.

Each family has a small fixed grid, declared in `strategies.py`.

## Pass criteria (all required, on the holdout test, base costs)

1. At least 150 trades per instrument.
2. Net expectancy > 0, and the 95% bootstrap confidence-interval lower bound (5,000 resamples, by day block) > 0.
3. Net profit factor ≥ 1.10.
4. Net expectancy > 0 in at least 3 of the 4 walk-forward weeks.
5. Net expectancy stays > 0 under stress (400 ms latency and the extra slippage).
6. Median holding time ≤ 30 s.

A candidate that fails any criterion is reported as **not validated**. It must not be described as profitable. If no candidate passes, the study reports that. The EA's strategies are then not replaced on the strength of this study, and any retained strategy stays labelled *unvalidated*.
