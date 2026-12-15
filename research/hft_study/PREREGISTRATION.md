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

---

## Amendment A4 — controlled-session study on fresh data (14 Dec 2026)

Written and committed **before any A4 data was downloaded**. It answers the owner's 14 Dec direction:
- test each approved strategy separately by trading session and instrument;
- use timezone-aware sessions and fresh unseen data;
- keep realistic costs;
- fix the acceptance criteria in advance.

The A1–A3 sample (2026-10-05 to 11-27) has been examined twice. It is **not** used for selection or tuning in A4. Its results stay as development and diagnostic evidence only.

### A4.1 Sessions (frozen; code: `sessions.py`; per-date audit: `session_calendar_A4.csv`)

| Session | Definition (local time) | Time zone |
|---|---|---|
| TOKYO | 09:00–12:00 | Asia/Tokyo |
| LDN_OPEN | 08:00–11:00 | Europe/London |
| LDN_NY_OVERLAP | intersection of London 08:00–17:00 and New York 08:00–17:00 core sessions | Europe/London, America/New_York |
| NY_OPEN | 08:00–11:00 | America/New_York |
| NY_LATE | 11:00–14:00 | America/New_York |

- **Time-zone conversion.** Local times are converted per date with the IANA time-zone database. UK and US daylight-saving changes are handled independently. Example: in the US-only DST weeks of 9–27 March 2026, the overlap is 12:00–17:00 UTC (5 h). In summer it is 12:00–16:00 UTC, and in winter 13:00–17:00 UTC.
- **Overlapping windows.** NY_OPEN lies inside LDN_NY_OVERLAP. A trade can count in both, so those two cohorts are **not independent** and are never pooled.
- **FX trading day.** The day rolls at 17:00 New York. Day-level resampling and feature warm-up use this day.
- **Broker server time.** For the calendar, it is *assumed* to be UTC+2, or UTC+3 while US DST is in force (Tickmill). The EA must verify this at runtime and must not rely on it (A4.9).

### A4.2 Data (fresh, never examined)

| Split | Dates (Mon–Fri) | Purpose |
|---|---|---|
| DEV | 2026-03-02 to 04-24 (8 weeks; includes the US-only-DST weeks) | One configuration per strategy × symbol, chosen from the existing grid |
| VAL | 2026-06-01 to 06-26 (4 weeks) | Session eligibility gate |
| TEST | 2026-08-03 to 09-11 (6 weeks, summer time) + 2026-11-30 to 12-11 (2 weeks, winter time) | Opened once |

- **Source and instruments.** Dukascopy bi5 ticks for EURUSD and XAUUSD.
- **Hours downloaded.** Every UTC hour touched by a window, plus one warm-up hour before each window. That is 15 files per day and 1,440 per symbol. Warm-up hours are never traded.
- **Provenance.** A download manifest (URL, HTTP status, bytes, sha256) is kept.
- **Missing or failed hours.** These are listed. A window with a missing hour is excluded, not filled in.
- **Market holidays (excluded from every cohort):** 3 Apr (Good Friday), 6 Apr (UK Easter Monday), 31 Aug (UK bank holiday), 7 Sep (US Labor Day).
- **Japanese holidays (excluded from TOKYO only):** 20 Mar, 11 Aug.
- **Rollover and maintenance.** The 17:00 New York rollover and the broker break are outside every window. The warm-up hour after rollover (23:00 UTC, before TOKYO) is never traded.

### A4.3 Cohorts

- **PRIMARY.** Tuesday–Thursday, ordinary quotes. All selection and pass/fail decisions use only this cohort.
- **ROBUSTNESS.** Monday and Friday, reported separately and never used for selection.
- **EVENT (excluded from PRIMARY and reported separately).** Entries within ±10 min of 08:30 and 10:00 New York on every weekday (scheduled US releases), and of 14:00 New York on 2026 FOMC decision days.
  - The FOMC dates are taken from the Federal Reserve's published 2026 schedule as listed in `sessions.py`.
  - No verified ECB/UK/Japan release calendar is available offline. Those events therefore stay in the ordinary cohorts. This is a stated limitation.
- **ABNORMAL (excluded from PRIMARY and reported separately).** Entries where the quoted spread exceeds the 99th percentile of that symbol × session's DEV spread distribution.

### A4.4 Strategies tested

Each strategy is the existing study implementation with its existing parameter grid:
- STR-01 (`S1_EXISTING`) and the current STR2 micro-pullback (`S2_EXISTING`);
- STR-03 (`STR03_BRK`), STR-04 (`STR04_NORM`) and STR-05 (`STR05_SNAP`);
- STR-16 (`STR16_ENV`, and `STR16_MA` with the owner's HFT_2 set on M1 and M5);
- STR-06 (`STR06_IMB`, experimental, reported but not eligible for activation).

The generic comparison families (MOM_VOL, MR_VOL, LEADLAG, PULLBACK_VOL) are dropped. They are not register strategies.

### A4.5 Cost model (A4 replaces A3's scenario structure)

**Commission.** Commission is per lot and linear in volume, so its equivalent in price ticks does not depend on trade size.
- EURUSD: contract 100,000. One 0.00001 tick on one lot = 100,000 × 0.00001 = USD 1.00. USD 3 per side → USD 6 per round turn = **6.0 ticks**.
- XAUUSD: contract 100 oz. One 0.01 tick on one lot = 100 × 0.01 = USD 1.00. USD 3 per side → **6.0 ticks**.
- These hold only for a **USD-denominated account** and Tickmill Raw. The EA does not rely on this equivalence: it uses the broker's live tick value and the owner's per-lot cost input.

**Spread.** Paid once, at the actual quote: buys fill at ask and are marked to bid; sells the reverse. **Slippage** is a separate per-side term. **Swap** is zero: every window ends before the 17:00 New York rollover, and the maximum hold (30 min) cannot reach it from any window.

| Scenario | Spread | Latency | Slippage per side | Commission | Role |
|---|---|---|---|---|---|
| BASELINE | Tickmill typical (A3 scaling: EURUSD ×1/3, XAUUSD ×9/50.7, mid unchanged) | 150 ms | 0 | 6 ticks | Selection and pass/fail |
| STRESS | Dukascopy raw spread (≈ 3× / 5.6× Tickmill typical) | 400 ms | 1 tick EURUSD / 5 ticks XAUUSD | 6 ticks | Must also be net > 0 to pass |
| FAVOURABLE | 0.75 × Tickmill typical | 50 ms | 0 | 6 ticks | Reported only; never used to pass |

### A4.6 Procedure

1. **DEV, PRIMARY, BASELINE.** For each strategy × symbol, choose **one** configuration from the existing grid: the highest net mean over all five sessions pooled (each trade counted once), with at least 150 trades. The same configuration is then used in every session, so session comparisons share identical rules. If no configuration has 150 trades, the strategy × symbol is INCONCLUSIVE.
2. **VAL, PRIMARY, BASELINE.** For each strategy × symbol × session, the session goes forward to TEST if VAL net mean > 0 with at least 50 trades. No parameter changes are allowed.
3. **TEST, PRIMARY.** Opened once, for the forwarded combinations only. A combination **PASSES** only if all of these hold:
   - at least 100 trades on at least 10 distinct FX days;
   - BASELINE net mean > 0, and the 95% day-block-bootstrap CI lower bound > 0 after a Holm correction over all forwarded combinations (10,000 resamples of FX days);
   - BASELINE profit factor ≥ 1.10;
   - STRESS net mean > 0;
   - median hold ≤ 30 s.

   Below the trade or day minimum it is **INCONCLUSIVE**. Otherwise it **FAILS**.
4. **Reporting.** For every strategy × symbol × session × split:
   - trades, net and gross expectancy, mid move, PF, drawdown;
   - mean, median, p90 and p99 hold;
   - share closed within 1/5/10/30/60 s;
   - spread and commission impact;
   - day-block CI.

   Also the ROBUSTNESS, EVENT and ABNORMAL cohorts, and these diagnostic regime splits of PRIMARY trades (DEV terciles fixed before VAL/TEST):
   - volatility: rolling σ;
   - spread;
   - tick-arrival rate: quotes per 60 s;
   - trend/range: |60 s mid move| / σ;
   - quote stability: share of quote gaps > 1 s in the previous 60 s.

   Regime splits are **never** used for selection.
5. **EA activation.** A strategy is enabled by default only in the sessions where it PASSED, and only after Tickmill DEMO confirms the cost and fill assumptions. Until then every strategy that has not passed stays disabled by default.

### A4.7 Pre-registered expectation

Given A1–A3 (gross skill below commission on EURUSD; XAUUSD STR-04/STR-16 closest), the expected outcome is no PASS on EURUSD. XAUUSD STR-04/STR-16 are the only plausible candidates. This is written down so that a positive result is not explained away and a negative one is not rescued.

### A4.8 What A4 cannot establish

- Tickmill's own spreads, fills, rejections, partial fills and latency. Those need the EA's DEMO log.
- ECB/BoE/BoJ event effects.
- Performance outside 2026.

### A4.9 EA session gating (implementation requirement, not a research parameter)

- The EA computes each session window from rule-based UK/US daylight-saving dates and fixed Tokyo time.
- It derives UTC from broker time using the observed broker-to-GMT offset, and refuses new entries if that offset is not a whole number of hours or half-hours, or changes unexpectedly.
- Outside a strategy's sessions it blocks new entries only. Open positions keep full protective management.

### A4.10 Consistency of time frames (owner request, 14 Dec 2026; added before any A4 data was downloaded)

The owner asked that per-session testing record the **most consistently profitable time frames**. "Time frame" covers two things.

1. **Chart timeframe** for bar-based logic: STR-16 bands on M1 vs M5 (owner: M1 production, M5 alternative). Both stay in the grid. Every session report shows M1 and M5 side by side with the same other parameters.
2. **Time-of-day sub-windows.** Each session is split into fixed 30-minute buckets, aligned to the local session start (for example LDN_OPEN 08:00–08:30 London time and so on).

**Consistency metric, per strategy × symbol × session × time frame:**
- the share of PRIMARY weeks with positive BASELINE net, separately in DEV, VAL and TEST;
- net mean and day-block CI in each split.

A time frame is **consistent** only if its net is positive in **all three** splits independently, with at least 30 trades in each. Results are ranked by the minimum of the three splits' week-positive shares.

**A4.10b — how results are reported (owner clarification, 14 Dec 2026).** This was added while the phase-1 DEV selection was running and before any sub-window result had been computed. It changes reporting only: buckets, metric and criteria are unchanged. The owner said "time frame" means clock-time ranges within each session, for example "1 hour after the London open" or "10:00–12:00 UTC".
- Every 30-minute bucket is labelled with its local clock time and with UTC times for both winter and summer, because UTC times shift with daylight saving.
- Adjacent buckets that are each consistent are joined into one range (for example 08:00–09:30 London). A joined range is described by its weakest bucket. It is **descriptive**: buckets are tested one by one, and a range is not a new test.
- Time between the five frozen windows is not studied. Examples: London 11:00 to the overlap start, and NY 14:00 to 17:00. The report states these gaps rather than filling them.

**Use.** This is a reported finding. It does not change A4.6 pass/fail. A sub-window or timeframe that is consistent but sits inside a session that did not PASS is recorded as a hypothesis for a future pre-registered study. It is not used to rescue that session. A consistent M1-vs-M5 choice inside a PASSED combination may set the EA default timeframe for that strategy.

## Amendment A5 — three mutually exclusive sessions (owner brief, 14 Dec 2026; recorded before any A5 result was computed)

**A5.1 Sessions.** Core hours are 08:00–17:00 local in London (`Europe/London`) and New York (`America/New_York`). Every boundary comes from `zoneinfo`; no UTC offset is hardcoded. The sessions are mutually exclusive, so no quote or trade is counted twice:
- **LONDON:** London 08:00 → start of the overlap.
- **OVERLAP:** max(London open, NY open) → min(London close, NY close).
- **NEW_YORK:** end of the overlap → New York 17:00 (the FX rollover).

Typical UTC bounds:
- Winter: 08–13, 13–17, 17–22.
- Summer: 07–12, 12–16, 16–21.
- DST-mismatch weeks (US clocks changed, UK not yet): 08–12, 12–17, 17–21.

Tokyo is not studied. Broker server time is only used to convert bounds inside the EA (GMT+2/+3 in Tickmill's convention). It is not used in research.

**A5.2 Data and days.** Same DEV, VAL and TEST dates and Dukascopy source as A4. Additional hours are downloaded to cover the full sessions. Excluded:
- market holidays, as in A4;
- quotes outside the three sessions;
- the 1-hour feature warm-up before each session, which is used for features only.

**A5.3 Frozen parameters: no re-tuning.** Each family uses the configuration selected on DEV in A4 (`results_a4/phase1_selection.json`). There is no new selection. STR-13 is added as an **experimental** diagnostic: slot sign trained on DEV only, |t| ≥ 2. STR-06 and STR-13 can never be validated.

**A5.4 Rules.** These are unchanged from A4:
- cohorts: Tue–Thu primary, with Mon/Fri robustness, EVENT and ABNORMAL reported separately;
- cost scenarios BASELINE, STRESS and FAVOURABLE;
- the VAL gate, the TEST verdict, and INCONCLUSIVE for samples that are too small;
- a minimum of 30 trades in each period for time-window consistency (A4.10/A4.10b).

**A5.5 Known limitation.** The DEV, VAL and TEST dates were already examined in A4 for the hours covered by the five A4 windows. A5 adds unseen hours, but it is not a fully fresh sample. Any A5 PASS therefore needs confirmation on new data (DEMO or new dates) before it can be called validated.

**A5.6 Not testable.** STR-07/08 have no data; STR-09 is deferred and has no approved pair; STR-10/11/12 are rejected; STR-14/15 are offline meta-models with no fixed rules. All of these are listed in the results as "not tested" with the reason.
