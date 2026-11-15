# STR-01 v0.4.0 — Historical source snapshot (never run)

**Disposition:** Preserved historical source lineage only; not the active observer.
**Owner-confirmed history:** STR-01 v0.4.0 was never run on Exness DEMO. No v0.4.0 Exness runtime capture, historical export, test session or test result exists.
**Original scope in the source code:** Exness Standard MT5 DEMO only; EURUSD family.
**Actual source verification:** Original static audit only; MetaEditor compile and native MT5 execution were NOT RUN.

This branch preserves the original v0.4.0 source snapshot and its engineering changes. The previous Exness-only runtime-test plan is cancelled. Do not install or run this source on Exness or Tickmill; it is not the active observer candidate.

## Active Tickmill successor

The active observer is STR-01 v0.4.1 on [feature/str01-v0.4.1-tickmill-demo](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo), with its own source tree:

- `src/STR1_v0.4.1/MQL5/Experts/TickScalper_STR1.mq5`
- `src/STR1_v0.4.1/MQL5/Scripts/STR1_CopyTicksRange_Export.mq5`
- `src/STR1_v0.4.1/MQL5/Scripts/STR1_NativeTests.mq5`
- `src/STR1_v0.4.1/MQL5/Include/TickScalper/`

Build ID: `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`. The successor is Tickmill DEMO-only and requires byte-exact `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` pins. It remains source-only until MetaEditor compilation, native MT5 testing and Tickmill DEMO runtime gates pass.

See:
- [v0.4.1 repository README](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/src/STR1_v0.4.1/README.md)
- [Tickmill DEMO observer specification](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/docs/V0.4.1_TICKMILL_DEMO_OBSERVER_SPEC_2026-11-15.md)
- [Current testing protocol](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/docs/TESTING_PROTOCOL.md)
- [v0.4.1 source and strategy audit](https://github.com/Flux-web3/TickScalper/blob/feature/str01-v0.4.1-tickmill-demo/src/STR1_v0.4.1/TICKMILL_PIVOT_SOURCE_REVIEW_2026-11-15.md)

## Historical engineering lineage

The source here contains the v0.4.0 connection-aware polling, bounded range-recovery, fixed CopyTicksRange buffers, millisecond-safe split, cursor-prefix and flag-quality work that was later reused in the Tickmill successor. This describes source contents, not an Exness runtime test or evidence capture.

The completed v0.3.0 Exness DEMO Runs A/B/C remain separate, immutable historical evidence. Do not modify or relabel those records.
