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

---

## Amendment A1 (2026-12-13, written before any study result was seen)

**Reason.** On 13 December 2026 the owner directed that the strategy study cover the whole TickScalper catalogue (STR-03, STR-04, STR-05, STR-16 and others), not only STR1, STR2 and the four alternative families. See `docs/STRATEGY_REGISTER_2026-12.md`.

**What had been seen before this amendment.** No evaluation result exists for the original six families. The only numbers produced so far came from a pipeline smoke test: the first grid configuration of five families, on about one day of partial EURUSD train data, run to check for bugs. Every one was net-negative. Those numbers were not used for any choice below.

**Unchanged.** Data, splits, cost model, latency model, the selection procedure (top 3 on train, then best on validation, then the holdout test once) and all six pass criteria are unchanged. They apply identically to the new families.

### New families

Every family's grid is fixed in `strategies.py` (`GRID`) in the same commit as this amendment.

Trade-tick thresholds use a per-symbol scale `s`: EURUSD 1, XAUUSD 10. This is the ratio of the EA's default stops (10 and 100 ticks).

1. **`STR03_BRK`: compression → expansion breakout (STR-03, rules reconstructed).**
   - `sigma` is the causal RMS of 1-second mid moves over the previous 10 minutes.
   - The market is *compressed* when the mid range over the previous `Wc` (∈ {30 s, 60 s}, excluding the current quote) is ≤ `c`·`sigma`, with `c` ∈ {4, 6}.
   - A breakout fires on the first quote after compression whose mid exceeds the range high by `b`·`sigma` (buy), or falls below the range low by `b`·`sigma` (sell), with `b` ∈ {0.5, 1.0}.
   - Exits are server stop and target: (TP, SL) ∈ {(2,1), (1,1)}·`sigma`, max hold ∈ {10 s, 30 s}. Spread cap as in the other families.
2. **`STR04_NORM`: impulse-normalised micro-pullback (STR-04).** This is PR #23's `evaluate_str03` rule set, ported with the same inequalities and epsilon.
   - Grid: impulse lookback ∈ {12, 20} changes; minimum impulse ∈ {4, 8}·`s` ticks.
   - Fixed: persistence ≥ 0.6; pullback depth fraction ∈ {(0.2, 0.5), (0.3, 0.7)}; 1–6 pullback quotes; buffer 1·`s` tick; setup age ≤ 3000 ms; inter-quote gap ≤ 500 ms.
   - Exits are either the EA's (stop 10·`s`, trail 12/8·`s`, 60 s hold) or the `sigma` rule (TP 1·`sigma`, SL 1·`sigma`, 30 s). 16 configurations.
3. **`STR05_SNAP`: post-shock snapback (STR-05).**
   - A shock is |mid move over `w`| ≥ `k`·`sigma_w`, with `w` ∈ {1000, 2000} ms and `k` ∈ {4, 6}.
   - Regime gate: the move over the 60 s *before* the shock window is < 3 `sigma_60s` (not a trending regime), and spread ≤ cap.
   - Entry fades the shock at the first quote within 2 s where the mid has retraced ≥ 20% of the shock from its running extreme.
   - Exits: TP = `f`·shock size (`f` ∈ {0.5, 1.0}); SL = distance to the shock extreme + 25% of the shock; max hold ∈ {10 s, 30 s}. 16 configurations.
4. **`STR06_IMB`: signed quote-change imbalance (STR-06; a proxy, not order flow).**
   - imbalance = (up mid-changes − down mid-changes) / `N` over the last `N` changes, `N` ∈ {20, 50}.
   - Entry on the first crossing of |imbalance| ≥ θ, θ ∈ {0.5, 0.7}, in its sign.
   - Exits: (TP, SL) ∈ {(1,1), (2,1)}·`sigma`, hold ∈ {5 s, 30 s}. 16 configurations.
5. **`STR13_TOD`: time-of-day seasonality (STR-13). Diagnostic, not a seconds strategy.**
   - The sign of each 30-minute UTC slot's mean mid return is estimated on the train weeks.
   - The rule trades the next slot in that sign only where the train t-stat |t| ≥ 2, held to the slot end.
   - It cannot meet criterion 6 by design. It is reported as an overlay diagnostic and is not eligible for seconds-horizon selection.
6. **`STR16_ENV`: WayGrowLite v1.2 public-reference Envelope reversal (STR-16). M1 chart assumed; the owner's modified EX4 is unavailable.**
   - **Bands.** Built from bid-based M1 bars, including the forming bar (shift 0). The lower band is SMA(5) of bar highs × (1 − dev/100); the upper band is SMA(5) of bar lows × (1 + dev/100).
   - **Setup.** The forming bar's high−low exceeds Filter ticks, and bid is below the lower band (buy setup) or above the upper band (sell setup).
   - **Entry.**
     - A Buy Stop is placed at ask + Limit and moved down whenever ask + Limit is lower. A Sell Stop mirrors this.
     - The order's server-side level lags the EA's computed level by the latency (modify round trip).
     - The order triggers at the first quote whose ask reaches the buy stop (or whose bid reaches the sell stop), and fills at that quote's price.
     - The initial SL is the stop price ∓ StopLoss.
   - **Exit.** A trailing SL at bid − Distance (buy) / ask + Distance (sell), raised from the first tick, also lagged by the latency. No TP. One order or position at a time.
   - **Cost gate.** The mean of the last 30 spreads + 6 commission ticks ≤ MaxSpreadPlusCommission.
   - **Parameter sets.**
     - Public defaults: Filter 150, SL 60, Limit 20, Distance 30, gate 12.
     - Owner's supplied set: Filter 15, SL 5, Limit 2, Distance 2, gate off.
     - Intermediate: Filter 50, SL 20, Limit 5, Distance 10, gate 12.
     - Ticks = MT5 points for both symbols. Each set is crossed with dev ∈ {0.02, 0.05}.
   - **Modes.**
     - `REF`: GTC, no time exit; a 30-minute simulation cap.
     - `HARD`: the pending order is cancelled after 10 s or when spread > cap, and max hold is 60 s.
   - 12 configurations. The latency-lagged trailing used here is an execution-model refinement specific to STR-16's pending/modify design. It does not change the original families' model.

### Reporting additions

- **Multiple testing.** With 12 families, each family's holdout result is also reported with a Bonferroni-adjusted bootstrap bound (lower 0.42% quantile, i.e. 95% family-wise). This is a robustness flag. The six gating criteria are unchanged.
- **Not run.** STR-14 (GP rule discovery) needs a separate experiment registry and nested walk-forward. STR-15 (Bayesian combination) is meaningful only once at least two candidates validate. Both are recorded as not run, with these reasons.
- **Not tested.** STR-07, STR-08, STR-09, STR-10, STR-11 and STR-12 are blocked, deferred or no-go, for the reasons given in the register.

## Amendment A2 (2026-12-13 ~23:20 UTC, written before any study result was seen)

**Reason.** The owner supplied the modified STR-16 EA (`HFT_2.ex4`; its logic is encrypted and unreadable) and its input file `Bam_SingleuserLicence.set`:

```
MagicNumber=1  FixedLots=200  StopLoss=5  TrailingStop=1  UseMM=false  Risk=1.0
MinLots=0.01  MaxLots=100000  MaxSpreadPlusCommission=19000  Limit=2  Distance=2
Filter=15  MAPeriod=3  MAMethod=3  StartHour=0 StartMinute=0 EndHour=23 EndMinute=59
```

**What the set file implies.**
- **It has no `Env_period`, `Env_deviation` or `Env_shift` inputs.** Those are the Envelope inputs of public v1.2. It does have `MAPeriod`/`MAMethod`.
  - In public v1.2, `iMA(MAPeriod, MAMethod, PRICE_LOW/PRICE_HIGH)` is computed but never used: it is a leftover of the original 2013 WayGrow logic.
  - Hypothesis (unverifiable without source): the modified EA uses MA bands rather than Envelopes. Buy-stop setup when bid < LWMA(3) of bar LOWs; sell-stop setup when bid > LWMA(3) of bar HIGHs. `MAMethod=3` is MT4 `MODE_LWMA`.
- **`MaxSpreadPlusCommission=19000` points makes the spread gate inactive.**
- **Lot size.** The v1.2 code computes lots = FixedLots / MODE_LOTSIZE when `UseMM=false`, then clamps to `[MinLots, MaxLots]`.
  - EURUSD (100,000 contract): 0.002, clamped to 0.01 lot.
  - XAUUSD (100 oz contract): **2.0 lots**.
  - This is independent of TickScalper's risk engine. TickScalper never uses it and keeps 0.25% risk per trade.
- **`TrailingStop=1` is read as "trailing enabled".** That matches public v1.2, which always trails while `Distance >= 0`.
- **The chart timeframe is still unknown**, so M1 and M5 are both tested.

**New family `STR16_MA` (4 configurations).**
- Bands: LWMA(3) of bid-based bar LOW and HIGH (shift 0, forming bar included, MT4 weights 3/2/1) on M1 or M5.
- Parameters: Filter 15, SL 5, Limit 2, Distance 2, gate off.
- Mode `REF` or `HARD`, as in A1.
- Everything else (pending trailing, lagged server levels, trailing stop, costs, selection, criteria) is identical to `STR16_ENV`.
- The Bonferroni flag now covers 13 families.

**What had been seen.** Only plumbing checks on one train-week day: signal and trade counts, and median holds. No P&L for any family. `STR16_ENV` still includes the owner set (15/5/2/2/off) under Envelope bands, so both band hypotheses are tested.

> **Correction note (13 Dec 2026, no effect on any criterion or rule).** Amendment A2's remark "keeps 0.25% risk per trade" is out of date. The owner has set the EA's default per-trade risk limit to 2%, editable (decision D7). The study measures results in ticks per trade and does not depend on this setting.

## Amendment A3 (2026-12-14 ~01:20 UTC, written while the primary run was in progress and before any of its output existed)

**Reason.** The owner supplied Tickmill's published Raw-account conditions:
- EURUSD: minimum 0.0, typical 0.1 pip.
- XAUUSD: minimum 0.00–0.08, typical $0.09.
- Commission: $3 per lot per side ($6 round turn) for both.

The full-sample Dukascopy median spreads are 3.0 ticks for EURUSD (0.3 pip) and 50.7 ticks for XAUUSD ($0.507). This is a data property, measured during the data-quality check before the study ran. Dukascopy spreads are therefore about 3× (EURUSD) and 5.6× (XAUUSD) Tickmill's typical spreads. The primary run overstates spread cost for Tickmill execution, by a large margin on XAUUSD.

**Secondary scenario `tickmill_scaled`.**
- Every quote keeps its Dukascopy mid. Its spread is multiplied by 1/3 (EURUSD) or 9/50.7 (XAUUSD), so news-time widening keeps its shape.
- Everything else is identical to the primary run: commission 6 ticks, latency 150/400 ms, stress slippage, spread caps, grids, the selection procedure and all six criteria.
- Run as `HFT_SPREAD_MODEL=tickmill_scaled python -m hft_study.run_study ...` into a separate output directory.
- The scaling uses the *typical* spread, not the minimum. The "0.0 most of the time" claim is not supported by the published typical figures, so it is not assumed.

**How the two runs are used.**
- **Primary (Dukascopy spreads)** remains the gating result.
- **A strategy that passes only under `tickmill_scaled`** is labelled *conditional pass, pending Tickmill DEMO spread verification*. The EA's latency/execution CSV log records real entry spreads and slippage, so the scaling assumption can be checked on DEMO before any such strategy is enabled by default.
- **A strategy that fails under `tickmill_scaled`** fails outright.
