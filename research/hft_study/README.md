# Seconds-horizon STR1/STR2 strategy study (research harness)

Status: **harness implemented and unit-tested; full study run pending data download.**
Results land in `RESULTS.md` (written after the run). Pass/fail criteria were fixed
in `PREREGISTRATION.md` before any evaluation and are not changed after seeing results.

| Module | Purpose |
|---|---|
| `data.py` | Decodes Dukascopy `.bi5` hourly tick files (proxy data, not Tickmill). Keeps only Tue–Thu 07–17 UTC and only quotes where bid or ask changed (mirrors the EA's tick buffer). |
| `sim.py` | Event-driven tick simulator: entry at ask/bid on the first quote at or after signal + latency; server stop / trailing stop on completed quotes, filled at the crossing quote (gaps paid in full); time and thesis exits pay latency; one position at a time; commission in ticks; optional stress slippage. |
| `strategies.py` | Candidate families: `S1_EXISTING`, `S2_EXISTING` (ports of the EA's current STR1/STR2 logic), `MOM_VOL`, `MR_VOL`, `LEADLAG`, `PULLBACK_VOL`, with their parameter grids. All features are causal (verified by test). |
| `run_study.py` | Train (weeks 1–4) → validation (5–6) → test (7–8), walk-forward over weeks 5–8, stress costs, bootstrap CIs, pass criteria. Writes `all_configs.json` and `study_report.json`. |

Run:

```
python3 -I research/scripts/dukascopy_download.py <raw_dir>
cd research && python3 -m hft_study.run_study <raw_dir> <cache_dir> <out_dir>
python3 -m unittest tests.test_hft_study
```

Limitations (also stated in RESULTS.md): Dukascopy quotes are a proxy for Tickmill's
feed; spreads, quote timing and fill behaviour differ. No broker rejections, requotes or
partial fills are simulated beyond the stress latency/slippage case. Simulation results are
**backtest** evidence only — never demo or live evidence.

## Amendment A1 catalogue families (`catalog.py`)

`run_study.run_family()` dispatches all 11 seconds-horizon families: the 6 original ones and `STR03_BRK`, `STR04_NORM`, `STR05_SNAP`, `STR06_IMB` and `STR16_ENV`. `STR13_TOD` is reported separately, as `str13_diagnostic`. Rules and grids are in `PREREGISTRATION.md` amendment A1. Unit tests are in `tests/test_hft_catalog.py`.

**STR-04 port equivalence (verified 2026-12-13).**
- **Method.** The numba port `_str04_scan` was run against PR #23's reference `tickscalper_research.str03.evaluate_str03`. The data was real Dukascopy EURUSD quotes from 2026-10-06 and 2026-10-07, the first 60,000 quotes of each day. There were 4 configurations: lookback 5–12, minimum impulse 1–4 ticks, persistence 0.3–0.6, depth bands 0.05–0.95.
- **Tick-integer prices.** When the reference is given tick-integer prices, the two implementations emit **identical** signals: 449 of 449, with the same quote indices and directions.
- **Raw float prices.** When the reference is given raw float prices, it misses a few signals, for example 62 against 65. Every missed signal sits exactly on a threshold. The reference computes displacement as `2.0000000000131024` or `1.9999999999908977` ticks for an exact 2-tick move, and spread as `4.000000000004` for a 4-tick spread.
- **Cause.** This is the same floating-point fragility that `TS_PriceToTicks` fixes in the EA (commit 33470f4). It is recorded as a defect finding in PR #23's reference. The port rounds prices to 1e-6 tick first, on purpose.
