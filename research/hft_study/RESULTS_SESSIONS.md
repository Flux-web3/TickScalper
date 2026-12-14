# Session study results (amendment A4): historical-data backtest only

**Run:** 14 Dec 2026. Code: `run_sessions.py` (commit 0942d0a plus the runtime fixes listed below). The rules were fixed in advance in `PREREGISTRATION.md` §A4 / A4.10 / A4.10b.
**Data:** Dukascopy tick data, freshly downloaded, every hour present.

| Symbol | Hours present | Quotes |
|---|---|---|
| EURUSD | 1,440 / 1,440 | 6.26 M |
| XAUUSD | 1,440 / 1,440 | 25.9 M |

The download manifest (`results_a4/data_manifest.jsonl.gz`) gives a sha256 for every file.

**Periods:**

| Period | Dates | Trading days |
|---|---|---|
| DEV | Mar–Apr 2026 | 40 |
| VAL | Jun 2026 | 20 |
| TEST | Aug–Dec 2026 | 40 |

- **Cohorts:** Tue–Thu is the primary cohort. Mon/Fri are robustness only. News days (EVENT) and abnormal-spread quotes are kept separate.
- **Costs:** BASELINE is Dukascopy spreads plus 6 USD/lot commission (6 ticks). STRESS and FAVOURABLE scenarios were also run.

**Evidence level:** this is a simulation on historical data. It is not paper trading, DEMO or live trading, and **no result here predicts live performance**.

## Answer

1. **No strategy passes on any session, for either symbol.**

   | Verdict | Strategy × session results |
   |---|---|
   | NOT_FORWARDED (failed the DEV/VAL gate) | 66 |
   | EXPERIMENTAL_NOT_ELIGIBLE (STR-06) | 10 |
   | FAIL on TEST | 3 |
   | INCONCLUSIVE | 1 |
   | PASS | **0** |

   The INCONCLUSIVE one is XAUUSD STR-04, London open: TEST −2.0 ticks/trade, 84 trades, PF 0.97.
2. **No consistently profitable time window exists (A4.10).** "Consistent" means net positive in all three periods, with at least 30 trades in each. **0 of 609** half-hour windows meet it. 18 were positive in at least one period, and only 2 in two periods. With 609 windows tested, that is about what chance alone produces.
3. **EURUSD:** every strategy loses in every session, 4–8 ticks per trade in most cells, about the size of the commission plus spread. Gross edge before costs is near zero. Spread and commission decide the outcome.
4. **XAUUSD:** every strategy loses heavily on average, 8 to 30 ticks per trade at baseline costs.

## The closest windows (not consistent; listed only so they are not lost)

Sorted by the number of periods that were positive with ≥ 30 trades, then by the weakest period. Cells show net ticks per trade (number of trades).

| Symbol | Strategy | Local time | UTC (winter / summer) | DEV | VAL | TEST |
|---|---|---|---|---|---|---|
| XAUUSD | STR04_NORM | 11:30-12:00 Tokyo | 02:30-03:00 / 02:30-03:00 UTC | -33.2 (76) | +14.2 (40) | +3.7 (48) |
| XAUUSD | STR05_SNAP | 13:00-13:30 New_York | 18:00-18:30 / 17:00-17:30 UTC | -40.5 (36) | +16.7 (30) | +7.2 (46) |
| XAUUSD | STR04_NORM | 08:30-09:00 London | 08:30-09:00 / 07:30-08:00 UTC | +31.3 (68) | +8.8 (4) | +19.7 (6) |
| XAUUSD | STR04_NORM | 09:00-09:30 London | 09:00-09:30 / 08:00-08:30 UTC | +13.9 (74) | +55.4 (19) | +0.5 (28) |
| XAUUSD | STR04_NORM | 08:00-08:30 New_York | 13:00-13:30 / 12:00-12:30 UTC | -2.1 (130) | +56.6 (14) | +6.3 (44) |
| XAUUSD | STR05_SNAP | 12:00-12:30 New_York | 17:00-17:30 / 16:00-16:30 UTC | -2.8 (28) | -4.0 (14) | +9.2 (30) |
| XAUUSD | STR04_NORM | 08:00-08:30 New_York | 13:00-13:30 / 12:00-12:30 UTC | -5.5 (124) | +56.6 (14) | +6.3 (44) |
| XAUUSD | STR05_SNAP | 12:30-13:00 New_York | 17:30-18:00 / 16:30-17:00 UTC | -8.8 (19) | -0.9 (11) | +15.7 (31) |

**How to read this table:**
- The first two rows are positive in VAL and TEST but badly negative in DEV. Those are reversals, not consistency.
- XAUUSD STR-04 at **08:30–09:30 London** (08:30–09:30 UTC in winter, 07:30–08:30 UTC in summer) is the only window positive in all three periods. It **fails the 30-trade minimum** in VAL (4 and 19 trades) and TEST (6 and 28 trades).
  - It is a **hypothesis** worth a dedicated pre-registered test on new data, ideally Tickmill's own ticks.
  - It is **not evidence**, and it must not become an EA preset on this basis.
- The same STR-04 London-open session as a whole is the single INCONCLUSIVE result: TEST −2.0 ticks/trade.

## Per-session results (Tue–Thu cohort, baseline costs)

Cells show net ticks per trade (number of trades). Each strategy uses the one configuration chosen on DEV (`results_a4/phase1_selection.json`). That choice was the best net result on DEV, and it was negative for every strategy.


#### EURUSD: net ticks per trade, Tue–Thu cohort, baseline costs (trades)

| Strategy | Session | DEV (Mar–Apr) | VAL (Jun) | TEST (Aug–Dec) | Verdict |
|---|---|---|---|---|---|
| STR1 | Tokyo | -7.0 (322) | -14.1 (8) | -7.4 (35) | NOT_FORWARDED |
| STR1 | LDN open | -5.6 (632) | -8.6 (41) | -6.9 (117) | NOT_FORWARDED |
| STR1 | Overlap | -7.0 (2011) | -5.1 (147) | -6.8 (607) | NOT_FORWARDED |
| STR1 | NY open | -6.8 (1442) | -5.3 (108) | -7.1 (487) | NOT_FORWARDED |
| STR1 | NY 11-14 | -7.0 (1053) | -6.1 (173) | -5.7 (142) | NOT_FORWARDED |
| STR2 | Tokyo | -6.4 (123) | -16.0 (1) | -3.1 (9) | NOT_FORWARDED |
| STR2 | LDN open | -4.6 (207) | -7.3 (8) | -8.0 (23) | NOT_FORWARDED |
| STR2 | Overlap | -6.8 (753) | -2.4 (36) | -7.0 (242) | NOT_FORWARDED |
| STR2 | NY open | -6.6 (566) | -2.2 (24) | -7.4 (203) | NOT_FORWARDED |
| STR2 | NY 11-14 | -6.5 (407) | -6.5 (93) | -5.4 (46) | NOT_FORWARDED |
| STR-03 | Tokyo | -7.2 (527) | -7.3 (415) | -7.1 (700) | NOT_FORWARDED |
| STR-03 | LDN open | -7.1 (239) | -6.8 (208) | -6.9 (407) | NOT_FORWARDED |
| STR-03 | Overlap | -6.6 (164) | -7.5 (108) | -7.3 (219) | NOT_FORWARDED |
| STR-03 | NY open | -6.2 (99) | -7.5 (82) | -7.4 (146) | NOT_FORWARDED |
| STR-03 | NY 11-14 | -6.7 (206) | -7.2 (214) | -6.9 (491) | NOT_FORWARDED |
| STR-04 | Tokyo | -1.4 (19) | -17.0 (1) | – (0) | NOT_FORWARDED |
| STR-04 | LDN open | -6.0 (35) | -11.4 (4) | +0.3 (1) | NOT_FORWARDED |
| STR-04 | Overlap | -4.1 (114) | +3.1 (8) | +0.3 (27) | NOT_FORWARDED |
| STR-04 | NY open | -3.7 (89) | +1.7 (4) | +0.1 (24) | NOT_FORWARDED |
| STR-04 | NY 11-14 | -5.5 (72) | -4.5 (23) | +2.1 (3) | NOT_FORWARDED |
| STR-05 | Tokyo | -6.5 (144) | -6.7 (94) | -7.2 (164) | NOT_FORWARDED |
| STR-05 | LDN open | -5.9 (102) | -6.2 (65) | -6.4 (92) | NOT_FORWARDED |
| STR-05 | Overlap | -5.5 (173) | -6.8 (74) | -6.3 (113) | NOT_FORWARDED |
| STR-05 | NY open | -5.5 (118) | -7.3 (57) | -5.0 (69) | NOT_FORWARDED |
| STR-05 | NY 11-14 | -7.1 (147) | -5.5 (80) | -7.4 (116) | NOT_FORWARDED |
| STR-06 | Tokyo | -7.3 (652) | -7.3 (138) | -7.3 (190) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | LDN open | -6.9 (1204) | -7.0 (280) | -6.7 (349) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | Overlap | -6.8 (1974) | -6.8 (470) | -6.9 (782) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | NY open | -6.8 (1310) | -6.9 (343) | -7.0 (591) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | NY 11-14 | -6.9 (1192) | -6.8 (286) | -6.9 (365) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-16 ENV | Tokyo | -7.5 (165) | – (0) | -8.7 (7) | NOT_FORWARDED |
| STR-16 ENV | LDN open | -4.2 (379) | -3.0 (14) | -4.1 (5) | NOT_FORWARDED |
| STR-16 ENV | Overlap | -5.2 (758) | -3.7 (59) | -5.4 (116) | NOT_FORWARDED |
| STR-16 ENV | NY open | -5.3 (595) | -4.2 (41) | -5.0 (89) | NOT_FORWARDED |
| STR-16 ENV | NY 11-14 | -6.9 (425) | -4.0 (108) | -6.8 (27) | NOT_FORWARDED |
| STR-16 LWMA | Tokyo | -6.5 (3639) | -6.8 (352) | -6.8 (663) | NOT_FORWARDED |
| STR-16 LWMA | LDN open | -5.7 (6591) | -6.1 (1216) | -6.4 (1977) | NOT_FORWARDED |
| STR-16 LWMA | Overlap | -6.0 (13560) | -6.1 (2911) | -6.4 (6186) | NOT_FORWARDED |
| STR-16 LWMA | NY open | -5.9 (9031) | -6.1 (2159) | -6.4 (4732) | NOT_FORWARDED |
| STR-16 LWMA | NY 11-14 | -6.1 (8440) | -6.1 (1632) | -6.5 (2066) | NOT_FORWARDED |

#### XAUUSD: net ticks per trade, Tue–Thu cohort, baseline costs (trades)

| Strategy | Session | DEV (Mar–Apr) | VAL (Jun) | TEST (Aug–Dec) | Verdict |
|---|---|---|---|---|---|
| STR1 | Tokyo | -19.4 (1378) | -16.8 (2392) | -15.0 (9488) | NOT_FORWARDED |
| STR1 | LDN open | -14.7 (3445) | -16.0 (2658) | -12.7 (5700) | NOT_FORWARDED |
| STR1 | Overlap | -16.6 (12006) | -15.6 (11098) | -13.7 (23246) | NOT_FORWARDED |
| STR1 | NY open | -16.7 (7584) | -15.8 (7907) | -13.3 (17630) | NOT_FORWARDED |
| STR1 | NY 11-14 | -17.0 (7765) | -15.6 (6539) | -14.7 (10697) | NOT_FORWARDED |
| STR2 | Tokyo | -19.3 (202) | -16.0 (606) | -14.4 (4093) | NOT_FORWARDED |
| STR2 | LDN open | -17.9 (955) | -15.7 (788) | -12.0 (2224) | NOT_FORWARDED |
| STR2 | Overlap | -17.2 (3981) | -15.2 (4092) | -13.0 (9577) | NOT_FORWARDED |
| STR2 | NY open | -17.2 (2386) | -15.2 (2847) | -12.5 (7235) | NOT_FORWARDED |
| STR2 | NY 11-14 | -17.8 (2674) | -16.2 (2556) | -14.1 (4532) | NOT_FORWARDED |
| STR-03 | Tokyo | -23.0 (2127) | -21.2 (960) | -20.6 (1588) | NOT_FORWARDED |
| STR-03 | LDN open | -20.0 (2243) | -17.1 (1083) | -16.7 (2126) | NOT_FORWARDED |
| STR-03 | Overlap | -20.1 (1551) | -17.5 (674) | -18.5 (1214) | NOT_FORWARDED |
| STR-03 | NY open | -20.3 (991) | -17.0 (478) | -18.7 (808) | NOT_FORWARDED |
| STR-03 | NY 11-14 | -18.8 (1385) | -18.7 (738) | -17.5 (1565) | NOT_FORWARDED |
| STR-04 | Tokyo | -26.5 (723) | -15.8 (326) | -12.2 (281) | NOT_FORWARDED |
| STR-04 | LDN open | -7.2 (349) | +12.8 (57) | -2.0 (84) | INCONCLUSIVE |
| STR-04 | Overlap | -18.4 (2205) | -8.2 (617) | -13.2 (831) | NOT_FORWARDED |
| STR-04 | NY open | -15.8 (1572) | -10.2 (457) | -15.5 (648) | NOT_FORWARDED |
| STR-04 | NY 11-14 | -25.5 (1102) | -15.2 (362) | -12.2 (251) | NOT_FORWARDED |
| STR-05 | Tokyo | -2.5 (212) | -27.3 (136) | -26.9 (236) | NOT_FORWARDED |
| STR-05 | LDN open | -19.6 (195) | -4.8 (96) | -23.4 (193) | NOT_FORWARDED |
| STR-05 | Overlap | -16.1 (205) | +16.3 (92) | -29.9 (175) | FAIL |
| STR-05 | NY open | -21.0 (145) | +18.2 (61) | -27.6 (120) | FAIL |
| STR-05 | NY 11-14 | -13.3 (181) | +2.4 (99) | -7.8 (185) | FAIL |
| STR-06 | Tokyo | -22.5 (10618) | -18.9 (4604) | -18.0 (7532) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | LDN open | -20.7 (10754) | -16.1 (4593) | -15.0 (7486) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | Overlap | -22.3 (19735) | -17.8 (8533) | -15.9 (15503) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | NY open | -22.5 (12877) | -18.2 (6089) | -15.7 (11416) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-06 | NY 11-14 | -21.4 (13385) | -18.2 (6115) | -16.1 (9210) | EXPERIMENTAL_NOT_ELIGIBLE |
| STR-16 ENV | Tokyo | -18.6 (169200) | -17.3 (94996) | -20.2 (167002) | NOT_FORWARDED |
| STR-16 ENV | LDN open | -16.2 (142024) | -13.5 (60375) | -14.4 (116408) | NOT_FORWARDED |
| STR-16 ENV | Overlap | -17.6 (320411) | -15.0 (132031) | -14.9 (246522) | NOT_FORWARDED |
| STR-16 ENV | NY open | -17.7 (202716) | -14.9 (91607) | -14.7 (176224) | NOT_FORWARDED |
| STR-16 ENV | NY 11-14 | -17.6 (233619) | -16.0 (106029) | -15.7 (166871) | NOT_FORWARDED |
| STR-16 LWMA | Tokyo | -18.8 (61376) | -17.6 (33735) | -20.5 (59227) | NOT_FORWARDED |
| STR-16 LWMA | LDN open | -15.9 (45595) | -13.3 (19773) | -14.3 (40674) | NOT_FORWARDED |
| STR-16 LWMA | Overlap | -17.3 (95161) | -15.3 (40903) | -15.3 (83640) | NOT_FORWARDED |
| STR-16 LWMA | NY open | -17.4 (60967) | -15.2 (29341) | -15.1 (59865) | NOT_FORWARDED |
| STR-16 LWMA | NY 11-14 | -17.1 (67861) | -15.8 (32805) | -15.8 (55250) | NOT_FORWARDED |

Full per-window, per-regime and per-scenario detail is in `results_a4/session_report.json.gz`.

## Decisions taken from this result (see D15)

- **No EA defaults change.** Every strategy stays OFF by default. Module parameters keep the owner's set-file values: the DEV-chosen configurations lost money, so adopting them would be fitting to noise.
- **No session preset is recommended as evidence-based.** The session inputs remain owner controls for DEMO observation.
- **No re-tuning on this data.** Any follow-up, such as the XAUUSD STR-04 London 08:30–09:30 hypothesis, needs a new pre-registration and data that has not been used yet.

## Runtime notes (no effect on results)

- Phase 1 now saves each configuration's result as it finishes (a checkpoint), so an interrupted run resumes. Phase 2 saves each job's trades to a per-job cache. Both are deterministic.
- The XAUUSD STR-16 configurations need about 3.2 GB each over the DEV period. With 4 workers the machine ran short of memory, so those were run with 1–2 workers. A day-boundary cache in `sim.py` removed a full pass over the tick data on every trade.
- The STR-05 "invalid value in cast" warning comes from empty-window ticks. Those ticks can never satisfy the entry condition, so the value is never used.
