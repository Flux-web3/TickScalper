# STR-01 v0.4.0 — historical, unrun source snapshot

**Disposition:** Preserved source lineage only. Not the active observer.  
**Scope encoded in this source:** Exness Standard MT5 DEMO only; EURUSD family.  
**Owner correction:** This observer was **never run on Exness DEMO**. No v0.4.0 Exness runtime dataset, session or exporter output exists.

This directory was merged as source on 13 November 2026. That merge did not constitute an MT5 compile or runtime test. Its broker gate remains Exness-specific and it must not be used on Tickmill.

## Active successor

The current owner direction is Tickmill MT5 DEMO. Use the separate STR-01 v0.4.1 source tree:

- `src/STR1_v0.4.1/MQL5/Experts/TickScalper_STR1.mq5`
- `src/STR1_v0.4.1/MQL5/Scripts/STR1_CopyTicksRange_Export.mq5`
- `src/STR1_v0.4.1/MQL5/Scripts/STR1_NativeTests.mq5`
- `src/STR1_v0.4.1/MQL5/Include/TickScalper/`

Branch: [feature/str01-v0.4.1-tickmill-demo](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo)  
Draft PR: [#7](https://github.com/Flux-web3/TickScalper/pull/7)  
Build ID: `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`.

The successor is read-only and source-only. Static source/schema review passed; MetaEditor compile, native MT5 tests and Tickmill DEMO runtime are NOT RUN. Do not install or distribute it until all gates pass.

Completed v0.3.0 Exness DEMO evidence remains separate and immutable. Preserve it without edits or relabelling.

Keep MT5 Algo Trading OFF and leave “Allow Algo Trading” unchecked for all observer tests.
