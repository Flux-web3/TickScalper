# Historical E0 DEMO execution test plan

**ARCHIVED — NOT THE CURRENT EA**

**Scope:** the earlier one-shot E0 mechanical execution harness, as tested on 20 November 2026. This plan is retained for audit history only. It is not the operating guide or acceptance plan for the dual-strategy PR #22 EA.

## Historical outcome

The owner attached the E0 harness to EURUSD and XAUUSD on Tickmill-Demo and recorded unarmed identity/attachment only. No order, deal or position lifecycle was proven in that submission. The paired BUY/SELL sequence and negative-preflight matrix remained outstanding.

## Important: old constraints do not apply to PR #22

The E0 harness had a **0.01-lot hard ceiling**, per-instance margin target and one-position-per-instrument test design. Those were harness-specific constraints. They are not the controls used by the PR #22 dual-strategy EA.

The current PR #22 EA has editable lot size (0.01 default, not maximum), editable per-trade/daily/combined risk and margin settings, separate strategy Magic Numbers, and account-wide exposure checks. Do not take settings or acceptance status from this historical E0 plan and apply them to PR #22.

## Historical acceptance criteria

The E0 harness required one-shot request → order/deal → stable position ID → server-side protection → close → complete flat-history reconciliation. Unknown or partial outcomes required manual review; blind retries were not allowed. Its telemetry distinguished request API time, transaction callback, position-poll detection and terminal ping.

## Current operating documents

- [PR #22 owner guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md)
- [Current DEMO testing protocol](TESTING_PROTOCOL.md)
- [Current E1/E2 as-built reference](EXECUTION_CORE_E1_E2_SPEC_v0.1.0.md)
- [Current Strategy-to-Execution contract](STRATEGY_EXECUTION_CONTRACT_v0.1.0.md)

**Current release boundary:** controlled owner testing on a dedicated Tickmill-Demo hedging account only. Broker-terminal order and lifecycle validation remain outstanding until demonstrated with the current PR #22 source and matching build.
