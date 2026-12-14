# Research decisions, rejected hypotheses and open questions

Full decision log: `docs/STR1_STR2_COMPLETION_DECISIONS_2026-12.md` (D1–D15). This file keeps the research view short.

## Decisions
| Date | Decision | Evidence |
|---|---|---|
| 14 Dec | D6: no catalogue family registered. STR1/STR2 are DEMO test strategies only. | RESULTS.md, 4-week study |
| 14 Dec | D15: A4 session study gives 0 PASS. No default changes, no evidence-based session preset, no re-tuning. | RESULTS_SESSIONS.md |
| 14 Dec | A5: retest using three mutually exclusive sessions (London-only / overlap / NY-only), with parameters frozen from A4, not re-tuned. | PREREGISTRATION §A5 |
| 14 Dec | The owner waived shadow mode. The next stage is controlled Tickmill **DEMO** execution, one strategy at a time. Never LIVE. | Owner brief, 14 Dec |

## Rejected or failed hypotheses
- STR-01/02/03/05/06/16 (both band types) on EURUSD and XAUUSD over seconds horizons: net negative in every session at baseline costs (A4).
- STR-13 time-of-day seasonality: no slot reached the threshold, and the sign was unstable across splits.
- STR-10/11/12: rejected on design grounds (no queue access, broker terms, tail risk).

## Open hypotheses (not evidence)
- XAU STR-04, 08:30–09:30 London: positive in all three A4 periods, but VAL had 4 and 19 trades and TEST 6 and 28 (< 30). Needs new data, ideally Tickmill DEMO ticks.

## Open questions
- Real Tickmill spread, commission, slippage and stop-order fill behaviour. Only DEMO can answer these.
- Whether Dukascopy spreads overstate Tickmill Raw spreads on XAUUSD. A3 suggests yes; the DEMO spread log will settle it.
