# TickScalper — STR-01 Observer and Strategy Research

**Current active observer candidate:** STR-01 v0.4.1 Tickmill DEMO successor  
**Build ID:** `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`  
**Broker scope:** Tickmill MT5 DEMO only  
**Instrument:** EURUSD family first; exact symbol suffix must be recorded  
**Mode:** Read-only observer; no order execution or position management  
**Status:** Source candidate only; not compiled, natively tested or run on Tickmill

## Corrected v0.4 history

The project owner confirms the v0.4.0 observer was **never run on Exness DEMO**. No v0.4.0 Exness runtime data exists. The original Exness-only source candidate is preserved on [feature/str01-v0.4.0](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.0) as an unrun source-lineage reference; its old Exness runtime plan is superseded.

The completed v0.3.0 Exness DEMO records are genuine historical evidence and remain immutable under `evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/`. Do not rewrite them or represent them as Tickmill data.

## Active development

The Tickmill successor is under development on [feature/str01-v0.4.1-tickmill-demo](https://github.com/Flux-web3/TickScalper/tree/feature/str01-v0.4.1-tickmill-demo). It reuses the reviewed collector/recovery engineering but is broker-bound to Tickmill DEMO, requires byte-exact `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` pins, and rejects unselected/unsupported profiles.

The active source tree is `src/STR1_v0.4.1/`. The original `src/STR1_v0.4.0/` tree is retained separately as historical, unrun source lineage.

### Workstream A — STR-01 strategy specification

- [STR-01 Strategy Specification v0.1.0](STR01_STRATEGY_SPECIFICATION_v0.1.0.md)
- Strategy: short-horizon tick momentum / directional continuation.
- Numeric thresholds, stop/exit parameters and expected-net-edge calibration remain open.
- The strategy is not yet frozen, profitable, production-approved or live-enabled.

### Workstream B — Tickmill DEMO observer

- [v0.4.1 Tickmill DEMO observer specification](V0.4.1_TICKMILL_DEMO_OBSERVER_SPEC_2026-11-15.md)
- Active source: `src/STR1_v0.4.1/MQL5/` (dedicated Tickmill successor tree).
- Read-only EA, historical exporter and synthetic-data native test script (150 assertions across 20 functions; feature engine and provisional STR-01 momentum logic now covered).
- Tickmill runtime, MetaEditor compile and native MT5 test gates remain NOT RUN.

## Repository evidence and tests

- [Current testing protocol](TESTING_PROTOCOL.md)
- [Tickmill pivot decision](TICKMILL_DEMO_PIVOT_DECISION_2026-11-15.md)
- [v0.3.0 final reconciliation](../evidence/project-owner/runtime-smoke-test/STR1_v0.3.0/FINAL_RECONCILIATION_AND_NEXT_ITERATION_2026-11-13.md)
- [v0.4.1 full static source/schema audit](src/STR1_v0.4.1/STATIC_SOURCE_AUDIT_2026-11-15.md) · [v0.4.1 pivot review](src/STR1_v0.4.1/TICKMILL_PIVOT_SOURCE_REVIEW_2026-11-15.md) · [Original v0.4.0 static audit (historical source snapshot only)](src/STR1_v0.4.0/STATIC_SOURCE_AUDIT_2026-11-13.md)

## Safety and release policy

- Keep MT5 Algo Trading OFF and the observer EA's Allow Algo Trading permission unchecked.
- Do not use the observer on a live account.
- Do not distribute the source candidate.
- Do not claim a compile, native test, Tickmill capture or profitability result until the corresponding evidence is reviewed.
- Tickmill DEMO is simulated and cannot establish the live slippage distribution. A controlled minimum-size Tickmill LIVE pilot remains mandatory after separate strategy, broker, execution and risk approvals.
