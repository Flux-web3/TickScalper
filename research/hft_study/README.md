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
