# HFT / seconds-horizon study — results

**Status:** both runs completed. Primary run (Dukascopy spreads, gating) and the A3 `tickmill_scaled` scenario (§3b). **No family passes in either.**
**Label:** historical-data backtest (Dukascopy ticks). Not paper, demo or live evidence.

## 1. What was run

| Item | Value |
|---|---|
| Pre-registration | `PREREGISTRATION.md` (e87b904) + amendments A1 (88e4de0), A2 (b4b13cb), A3 (992a03a) |
| Code | primary run on commit 46bf81c (study code identical to the A3 commit except the spread-model switch, default `dukascopy`) |
| Data | Dukascopy bi5 ticks, EURUSD and XAUUSD, Tue–Thu 07–17 UTC, 8 weeks from 2026-10-05; 24 days and 264 hours per symbol, none missing |
| Quotes | EURUSD 1,432,586 (median spread 3.0 trade ticks, p90 4.0); XAUUSD 5,616,050 (median 50.7, p90 58.0) |
| Splits | train weeks 1–4 · validation 5–6 · **test 7–8 (opened once)** · walk-forward over weeks 5–8 (each week picked on the 4 weeks before) |
| Execution | 150 ms latency, 750 ms cooldown, commission 6 trade ticks per round turn (Tickmill Raw $6/lot on both symbols), spread paid at the quote; stress: +1 tick (EUR) / +5 ticks (XAU) slippage per side |
| Selection | train top 3 by net mean (≥150 train trades) → best on validation → test once |
| Pass criteria (all needed) | ≥150 test trades; net mean > 0 with 95% CI low > 0; PF ≥ 1.10; walk-forward positive in ≥3 of 4 weeks; stress net > 0; median hold ≤ 30 s |
| Runtime | 1,207 s |

## 2. Result: no family passes

Test-set (weeks 7–8) figures, in trade ticks (EURUSD tick 0.00001, XAUUSD tick 0.01):

- **Gross** is P&L after spread, before commission.
- **Mid move** is the mid-price move in the trade's direction from entry to exit, excluding both spread and commission.
- **Net** is gross minus the 6-tick commission.

| Symbol | Family | Test trades | Win % | Gross mean | Mid move | Net mean | Net 95% CI | PF | Max DD | Hold median s | ≤1/5/10/30/60 s % | WF +weeks | Stress net |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| EURUSD | S1_EXISTING | 365 | 17.8 | -2.53 | 0.44 | -8.53 | [-9.90, -7.69] | 0.15 | 3113 | 12.2 | 6/27/44/73/90 | 0/4 | -10.67 |
| EURUSD | S2_EXISTING | 85 | 17.6 | -1.85 | 1.22 | -7.85 | [-9.45, -4.03] | 0.17 | 724 | 7.8 | 9/40/60/86/95 | 0/4 | -10.06 |
| EURUSD | MOM_VOL | 12682 | 0.1 | -2.89 | 0.13 | -8.89 | [-9.00, -8.79] | 0.00 | 112688 | 1.6 | 42/73/97/100/100 | 0/4 | -10.88 |
| EURUSD | MR_VOL | 4044 | 0.0 | -3.00 | -0.02 | -9.00 | [-9.24, -8.76] | 0.00 | 36386 | 1.2 | 47/82/97/100/100 | 0/4 | -10.95 |
| EURUSD | LEADLAG | 5893 | 0.1 | -2.87 | 0.11 | -8.87 | [-9.03, -8.70] | 0.00 | 52270 | 1.6 | 42/91/99/100/100 | 0/4 | -10.89 |
| EURUSD | PULLBACK_VOL | 678 | 0.7 | -2.94 | 0.20 | -8.94 | [-9.12, -8.64] | 0.00 | 6064 | 1.4 | 45/74/89/100/100 | 0/4 | -10.84 |
| EURUSD | STR03_BRK | 2167 | 0.0 | -2.95 | 0.07 | -8.95 | [-9.16, -8.79] | 0.00 | 19405 | 2.0 | 38/68/84/100/100 | 0/4 | -10.87 |
| EURUSD | STR04_NORM | — (NO_CONFIG_WITH_ENOUGH_TRAIN_TRADES; best train 1 trades) | | | | | | | | | | | |
| EURUSD | STR05_SNAP | 94 | 13.8 | -1.66 | 1.76 | -7.66 | [-8.43, -6.80] | 0.10 | 721 | 10.3 | 15/31/43/100/100 | 0/4 | -10.20 |
| EURUSD | STR06_IMB | 3729 | 0.1 | -2.93 | 0.10 | -8.93 | [-9.13, -8.79] | 0.00 | 33296 | 1.3 | 45/77/98/100/100 | 0/4 | -10.92 |
| EURUSD | STR16_ENV | 40 | 22.5 | -2.48 | 0.74 | -8.48 | [-12.94, -5.00] | 0.22 | 339 | 13.9 | 5/20/40/78/95 | 0/4 | -10.28 |
| EURUSD | STR16_MA | 8689 | 2.7 | -3.21 | 0.31 | -9.21 | [-9.48, -8.90] | 0.01 | 80030 | 3.0 | 21/67/87/99/100 | 0/4 | -11.23 |
| XAUUSD | S1_EXISTING | — (NO_CONFIG_WITH_ENOUGH_TRAIN_TRADES; best train 4 trades) | | | | | | | | | | | |
| XAUUSD | S2_EXISTING | — (NO_CONFIG_WITH_ENOUGH_TRAIN_TRADES; best train 1 trades) | | | | | | | | | | | |
| XAUUSD | MOM_VOL | 3092 | 0.9 | -43.08 | 0.55 | -49.08 | [-53.05, -45.03] | 0.01 | 151750 | 0.1 | 99/100/100/100/100 | 0/4 | -60.66 |
| XAUUSD | MR_VOL | 9745 | 0.6 | -44.22 | -0.31 | -50.22 | [-53.72, -46.33] | 0.00 | 489419 | 0.1 | 99/100/100/100/100 | 0/4 | -60.14 |
| XAUUSD | LEADLAG | 30942 | 0.3 | -43.37 | 0.27 | -49.37 | [-52.96, -45.57] | 0.00 | 1527632 | 0.1 | 99/100/100/100/100 | 0/4 | -59.87 |
| XAUUSD | PULLBACK_VOL | 2829 | 1.0 | -43.92 | 0.29 | -49.92 | [-53.17, -46.78] | 0.01 | 141212 | 0.1 | 97/100/100/100/100 | 0/4 | -60.13 |
| XAUUSD | STR03_BRK | 201 | 1.0 | -41.13 | 0.22 | -47.13 | [-52.50, -42.19] | 0.01 | 9474 | 0.1 | 97/100/100/100/100 | 0/4 | -57.37 |
| XAUUSD | STR04_NORM | 260 | 4.2 | -42.99 | 0.97 | -48.99 | [-51.04, -44.44] | 0.03 | 12738 | 0.1 | 92/100/100/100/100 | 0/4 | -57.57 |
| XAUUSD | STR05_SNAP | 355 | 16.9 | -43.08 | 2.96 | -49.08 | [-56.37, -37.15] | 0.18 | 17422 | 1.2 | 47/68/80/95/100 | 0/4 | -64.07 |
| XAUUSD | STR06_IMB | 386 | 1.6 | -44.07 | -0.28 | -50.07 | [-53.65, -46.52] | 0.01 | 19326 | 0.1 | 96/99/100/100/100 | 0/4 | -59.66 |
| XAUUSD | STR16_ENV | 269825 | 0.3 | -44.72 | 0.49 | -50.72 | [-54.06, -47.18] | 0.00 | 13684429 | 0.1 | 99/100/100/100/100 | 0/4 | -60.38 |
| XAUUSD | STR16_MA | 92202 | 0.3 | -44.52 | 0.52 | -50.52 | [-53.53, -47.23] | 0.00 | 4658481 | 0.1 | 99/100/100/100/100 | 0/4 | -60.25 |

**Not selected:**
- **XAUUSD S1/S2 EXISTING:** at most 4 train trades. The current STR1/STR2 thresholds are calibrated in EURUSD ticks and almost never fire on gold.
- **EURUSD STR04_NORM:** at most 1 train trade. The PR #23 thresholds are too strict on these 8 weeks.

## 3. Why every family fails

The *mid move* column is the whole story. It is the raw directional skill of each signal before any cost.

| | Best mid move per trade | Round-trip cost (spread + commission) |
|---|---|---|
| EURUSD | +1.76 ticks (STR05_SNAP); most families +0.1 to +0.4 | ≈ 3 + 6 = 9 ticks |
| XAUUSD | +2.96 ticks (STR05_SNAP); most families +0.2 to +0.6 | ≈ 50.7 + 6 = 57 ticks |

For the configurations selected under Dukascopy spreads, the commission alone (6 ticks) is larger than the best measured skill on both symbols.

> **Correction (after the A3 run).** An earlier draft of this section said no spread assumption, even zero, could make any family pass. That holds only for the configurations selected in the primary run. With Tickmill-level spreads, selection picks different configurations, and one has more skill than the commission: XAUUSD STR04_NORM, with a mid move of +11.2 ticks (§3b). It still fails, but by a smaller margin.

- **Walk-forward:** positive in 0 of 4 weeks for every family.
- **Stress:** net is worse by about the added slippage, as expected.
- **Profit factor:** ≤ 0.22 everywhere.

**Degenerate XAUUSD results.** Several XAUUSD rows have 0.1 s median holds and win rates under 1%. Their stop distances (in particular the owner's STR16_MA set: SL 5, Distance 2 points) sit **inside the ~51-tick spread**, so the stop triggers on the first quote after entry. This is a property of the configuration on gold, not a simulator fault.
- The owner's HFT_2 set file specifies 5-point distances for its broker. Tickmill's typical gold spread is 9 ticks, so even there the stop is inside the spread.

**STR-13 time-of-day (diagnostic only, not eligible).**
- EURUSD: no half-hour slot met the train threshold.
- XAUUSD: the sign flips between train (+189), validation (−391) and test (+538 ticks per trade, n=6, CI [−155, +1653]). This is noise, not an edge.

## 3b. A3 scenario: Tickmill Raw typical spreads (`tickmill_scaled`)

**Method.**
- Same pre-registered pipeline, with each quote's spread scaled to Tickmill's published typical spread and the mid kept unchanged.
- Scale factors: EURUSD ×1/3, giving a 1.0-tick median spread (0.1 pip); XAUUSD ×9/50.7, giving 9.0 ticks (\$0.09).
- Commission stays at 6 ticks.
- Run on commit 2fd6cda; the research code is unchanged since 992a03a. Runtime 855 s.
- Under A3 this scenario can only produce a *conditional* pass, and it is the primary run that decides. A fail here is a fail.

| Symbol | Family | Test trades | Win % | Gross mean | Mid move | Net mean | Net 95% CI | PF | Hold median s | WF +weeks | Stress net | PASSED |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| EURUSD | S1_EXISTING | 364 | 21.2 | -0.58 | 0.38 | -6.58 | [-7.97, -5.81] | 0.22 | 13.2 | 0/4 | -8.54 | False |
| EURUSD | S2_EXISTING | 85 | 21.2 | 0.06 | 1.05 | -5.94 | [-7.63, -1.92] | 0.24 | 7.9 | 0/4 | -8.29 | False |
| EURUSD | MOM_VOL | 7351 | 1.2 | -0.90 | 0.12 | -6.90 | [-6.98, -6.78] | 0.00 | 5.3 | 0/4 | -8.85 | False |
| EURUSD | MR_VOL | 7565 | 0.0 | -1.14 | -0.05 | -7.14 | [-7.26, -7.02] | 0.00 | 3.7 | 0/4 | -9.05 | False |
| EURUSD | LEADLAG | 2287 | 0.2 | -0.86 | 0.16 | -6.86 | [-6.96, -6.74] | 0.00 | 2.8 | 0/4 | -8.87 | False |
| EURUSD | PULLBACK_VOL | 154 | 2.6 | -0.33 | 0.99 | -6.33 | [-7.02, -5.70] | 0.00 | 4.1 | 0/4 | -8.49 | False |
| EURUSD | STR03_BRK | 2093 | 0.1 | -1.02 | 0.07 | -7.02 | [-7.10, -6.93] | 0.00 | 5.8 | 0/4 | -8.95 | False |
| EURUSD | STR04_NORM | — (NO_CONFIG_WITH_ENOUGH_TRAIN_TRADES) | | | | | | | | | | |
| EURUSD | STR05_SNAP | 94 | 20.2 | 0.69 | 1.84 | -5.31 | [-6.23, -4.55] | 0.19 | 10.6 | 0/4 | -7.65 | False |
| EURUSD | STR06_IMB | 3469 | 0.2 | -0.96 | 0.12 | -6.96 | [-7.02, -6.88] | 0.00 | 4.3 | 0/4 | -8.89 | False |
| EURUSD | STR16_ENV | 4476 | 7.6 | -0.48 | 0.51 | -6.48 | [-6.71, -6.19] | 0.05 | 2.9 | 0/4 | -8.50 | False |
| EURUSD | STR16_MA | 6576 | 7.4 | -0.49 | 0.51 | -6.49 | [-6.68, -6.26] | 0.04 | 4.0 | 0/4 | -8.51 | False |
| XAUUSD | S1_EXISTING | 30665 | 28.8 | -6.85 | 1.15 | -12.85 | [-13.97, -11.78] | 0.35 | 1.1 | 0/4 | -23.55 | False |
| XAUUSD | S2_EXISTING | 15171 | 28.5 | -6.66 | 1.28 | -12.66 | [-13.65, -11.56] | 0.36 | 1.1 | 0/4 | -23.25 | False |
| XAUUSD | MOM_VOL | 23873 | 22.6 | -7.93 | 1.26 | -13.93 | [-14.60, -13.22] | 0.28 | 0.6 | 0/4 | -24.21 | False |
| XAUUSD | MR_VOL | 9914 | 26.4 | -9.59 | -0.04 | -15.59 | [-16.22, -14.84] | 0.13 | 0.4 | 0/4 | -24.40 | False |
| XAUUSD | LEADLAG | 3666 | 26.1 | -5.88 | 2.62 | -11.88 | [-12.66, -10.83] | 0.33 | 1.8 | 0/4 | -22.22 | False |
| XAUUSD | PULLBACK_VOL | 883 | 28.8 | -9.20 | 0.82 | -15.20 | [-18.45, -11.43] | 0.49 | 1.9 | 0/4 | -26.35 | False |
| XAUUSD | STR03_BRK | 205 | 25.4 | -6.51 | 2.63 | -12.51 | [-15.52, -8.46] | 0.36 | 1.2 | 0/4 | -23.17 | False |
| XAUUSD | STR04_NORM | 383 | 46.0 | 2.96 | 11.19 | -3.04 | [-10.81, 3.28] | 0.95 | 12.3 | 0/4 | -18.03 | False |
| XAUUSD | STR05_SNAP | 131 | 40.5 | -7.30 | 2.43 | -13.30 | [-22.28, 0.71] | 0.68 | 10.2 | 0/4 | -24.94 | False |
| XAUUSD | STR06_IMB | 1958 | 29.4 | -7.43 | 1.84 | -13.43 | [-14.38, -12.28] | 0.44 | 1.8 | 0/4 | -23.53 | False |
| XAUUSD | STR16_ENV | 1757 | 34.9 | 1.41 | 7.52 | -4.59 | [-9.24, -3.44] | 0.79 | 3.2 | 1/4 | -15.19 | False |
| XAUUSD | STR16_MA | 73914 | 11.8 | -6.34 | 1.66 | -12.34 | [-13.11, -11.58] | 0.16 | 0.2 | 0/4 | -22.44 | False |

**Reading it.**
- **Nothing passes.** Walk-forward is positive in 0 of 4 weeks for every family, except XAUUSD STR16_ENV at 1 of 4.
- **Closest: XAUUSD STR04_NORM** (normalised pullback-continuation, PR #23 port).
  - Net −3.04 ticks per trade, 95% CI [−10.8, +3.3], PF 0.95, n=383, median hold 12.3 s.
  - It fails on mean, CI, PF, walk-forward (0/4) and stress (−18.0).
  - Its +11.2-tick mid move is the largest skill measured in the study. On a single unadjusted test it is not distinguishable from zero.
- **Next: XAUUSD STR16_ENV.** Net −4.59, PF 0.79, walk-forward 1/4, stress −15.2.
- **EURUSD:** every family stays between −5.3 and −7.1 ticks. Its skill (≤1.8 ticks) remains below the commission.
- **STR1/STR2 on XAUUSD** now fire often, because the narrower spread passes the spread cap. Both lose about 12.7–12.9 ticks per trade with 1.1 s median holds.

**Implication.** A gold strategy with holds of roughly 10 s or more is the only area where the measured skill is of the same order as Tickmill's costs. Any follow-up must be a **new pre-registered study on fresh, unseen data**. These 8 weeks have now been looked at twice, so re-tuning on them would be data-mining.

## 4. HFT classification

None of the strategies is institutional HFT. That needs co-located, sub-millisecond execution and an exchange or ECN order book, which none of this has.

- **STR1/STR2 and the catalogue families** are, by design, retail low-latency HFT-*style* scalping: decisions on ticks, holds of 1–30 s, MT5 over the internet.
- **Measured holds** (test medians): 1–14 s on EURUSD, 0.1–1.2 s on XAUUSD (the stop-inside-spread artefact). On EURUSD, 6–47% of trades close within 1 s, 27–91% within 5 s, and 73–100% within 30 s.
- **Economic classification:** on these costs every one is a **loss-making** scalping approach. The seconds horizon gives too little price movement per trade to pay a 6-tick commission.

## 5. What was not measured

- **Broker latency (p50/p90/p99), rejection rate and partial-fill rate:** not measured. That needs the EA's DEMO execution log on a Tickmill DEMO account. The EA writes it (latency CSV), but no DEMO session has been run in this work.
- **Session/regime breakdown:** only weekly results (walk-forward) were computed. Because gross skill is about 0 in every week and family, a finer regime split cannot produce a passing configuration under the pre-registered rules. Running one now would be post-hoc data-mining.

## 6. Decision

See `docs/STR1_STR2_COMPLETION_DECISIONS_2026-12.md` (D6 update):
- STR1/STR2 are **not validated**. They are kept only as DEMO test strategies, with entries off by default per chart.
- No catalogue family is approved.
- No new strategy module is registered in the EA.
