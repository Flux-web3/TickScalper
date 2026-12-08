# Project documentation

## Current PR #19 references

1. [Owner setup and input guide](../src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) — installation, editable controls, risk-policy updates, emergency-halt recovery and controlled DEMO use.
2. [Current testing protocol](TESTING_PROTOCOL.md) — build identity, permissions, test order and evidence requirements.
3. [E1/E2 as-built reference](EXECUTION_CORE_E1_E2_SPEC_v0.1.0.md) — account exposure, risk arithmetic, ledger, entry/exit lifecycle and known technical constraints.
4. [Strategy-to-Execution contract](STRATEGY_EXECUTION_CONTRACT_v0.1.0.md) — STR-01/STR-02 boundary and implementation status.
5. [GitHub evidence-upload instructions](GITHUB_WORKFLOW.md) — redaction and runtime evidence handling.

## Historical or separate builds

- [E0 execution test plan](DEMO_EXECUTION_TEST_PLAN_v0.1.0.md) — archived; applies only to the old one-shot execution harness. Its 0.01-lot and per-instance margin constraints do not apply to PR #19.
- [E1/E2 source compile probe](../src/STR1_EXECUTION_CORE_E1_E2_v0.1.0/README.md) — earlier reusable-core probe and its evidence.
- [STR-01 integrated DEMO observer](../src/STR1_INTEGRATED_DEMO_EA_v0.1.0/README.md) — separate read-only/data-observer build, not the PR #19 trading EA.

## Notion project records

- [Engineering Home and canonical project record](https://app.notion.com/p/4111ae148ede813abbadcd74521d3ba0)
- [Dual Strategy DEMO EA — First Test Guide](https://app.notion.com/p/42f1ae148ede81659d1ee29564cac0b8)

**Release boundary:** PR #19 remains private, draft, open and unmerged. Only controlled owner testing on a dedicated Tickmill-Demo hedging account is in scope. LIVE use, community distribution and profitability claims are not approved.
