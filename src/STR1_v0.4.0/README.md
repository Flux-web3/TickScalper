# STR-01 v0.4.0 — historical source lineage (never run)

**Disposition:** Preserved historical source snapshot. Not the active observer.  
**Corrected owner statement:** STR-01 v0.4.0 was never run on Exness DEMO. No v0.4.0 Exness runtime capture, export or test dataset exists. The old Exness-only runtime plan is cancelled.

This directory preserves the original v0.4.0 source and its static review history. It must not be installed or used as the current Tickmill observer.

## Current successor

The active Tickmill DEMO observer is **STR-01 v0.4.1**, stored in:

- `src/STR1_v0.4.1/MQL5/Experts/TickScalper_STR1.mq5`
- `src/STR1_v0.4.1/MQL5/Scripts/STR1_CopyTicksRange_Export.mq5`
- `src/STR1_v0.4.1/MQL5/Scripts/STR1_NativeTests.mq5`
- `src/STR1_v0.4.1/MQL5/Include/TickScalper/`

Build ID: `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`. Broker profile: Tickmill DEMO only. Exact `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` pins are required. The source has not been compiled, natively tested or run on Tickmill.

See [v0.4.1 README](../STR1_v0.4.1/README.md), [Tickmill observer specification](../../docs/V0.4.1_TICKMILL_DEMO_OBSERVER_SPEC_2026-11-15.md), and [testing protocol](../../docs/TESTING_PROTOCOL.md).

The v0.3.0 Exness DEMO evidence remains a separate, immutable historical dataset. Do not rewrite or relabel it.
