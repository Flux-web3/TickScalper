# TickScalper

**Private repository · MetaTrader 5 / MQL5 · EURUSD + XAUUSD**

TickScalper is being developed as a tick-driven MT5 scalping Expert Advisor. The intended product is trade-capable, but the current STR-01 implementation is a research candidate and is not connected to broker execution.

## Current verified state — 20 November 2026

### Delivery stack

| Track | PR | State |
|---|---|---|
| v0.4.1 read-only observer predecessor | [#7](https://github.com/Flux-web3/TickScalper/pull/7) | Open / draft / unmerged |
| v0.4.2 read-only observer | [#8](https://github.com/Flux-web3/TickScalper/pull/8) | Open / draft / unmerged |
| Historical Strategy Tester coverage | [#9](https://github.com/Flux-web3/TickScalper/pull/9) | Open / draft / unmerged; parallel workstream |
| E0 one-shot DEMO execution harness | [#10](https://github.com/Flux-web3/TickScalper/pull/10) | Open / ready for review / unmerged |
| E1/E2 execution and account-risk core | [#13](https://github.com/Flux-web3/TickScalper/pull/13) | Open / ready for review / unmerged |
| E0/E1 safety hardening | [#14](https://github.com/Flux-web3/TickScalper/pull/14) | Open / ready for review / unmerged |
| STR-01 tick-momentum candidate | [#15](https://github.com/Flux-web3/TickScalper/pull/15) | Open / draft / unmerged |

The execution stack is layered: PR #10 is based on the v0.4.2 branch from PR #8; PR #13 builds on #10; PR #14 builds on #13; PR #15 builds on #14. PR #9 is a separate historical-data workstream based on v0.4.2. **No listed PR is merged into `main`.** A stacked PR is not independently releasable.

**Documentation/evidence review PRs:** [#16 — repository docs and 20 Nov owner evidence](https://github.com/Flux-web3/TickScalper/pull/16) is a draft against `main`; [#17 — implementation-stack documentation](https://github.com/Flux-web3/TickScalper/pull/17) is a draft stacked on the STR-01 candidate branch. Both are documentation/evidence-only, open and unmerged.

### Latest native build

- Current candidate PR head: `d4176acf218d95c0549cdea80773ac400af3e6e8`.
- [GitHub Actions run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406) succeeded against that PR head.
- MetaEditor / terminal build in CI: **5.0.0.6327**.
- Source-policy tests: **75/75 E1/E2 + 9/9 STR-01 candidate** passed.
- E0 harness, E1/E2 no-trade probe and STR-01 candidate synthetic probe: **0 errors / 0 warnings** for all three compile targets.
- [Artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438); downloaded ZIP SHA-256: `d3796846929a90bbba275e9d7ba7623a77fd7f61eb8eda25ae6cd946ffb958a6`.
- Manifest provenance: PR head `d4176acf…`; manifest source commit (the PR merge-context tree) `6f8263e333c6b5c658b6afe08287dd677c7f6b55`. All **15/15** manifest hashes and byte counts were recomputed and matched.
- Candidate probe EX5 SHA-256: `712F84FA4E4E98DD2047C914B466FF38B407AAAD7A57C8538C2D331EFB4E14FA`.

Compile and source-policy evidence do not constitute owner-terminal probe execution, broker order acceptance or strategy-performance evidence.

### Owner E0 submission — 20 November

The submission in [the E0 evidence folder](evidence/project-owner/TICKSCALPER%20DEMO%20PREFLIGHT/runtime-execution-e0/) records separate EURUSD and XAUUSD attachments on Tickmill-Demo:

- Both instances printed `READY_UNARMED`; identity records show Tickmill Ltd / Tickmill-Demo / DEMO and the expected symbol.
- Both summaries report `NOT_ARMED_NO_TRADE`, `arm_execution=false`, one readiness event and zero order, deal or position tickets.
- This **passes the unarmed identity/attachment preflight only**. Negative tests, paired BUY/SELL order lifecycle, position-history reconciliation and E1/E2 terminal runtime remain open.
- The owner run does not contain the attached EX5 SHA-256 or source commit; the exact binary-to-CI-artifact mapping is **unverified**.
- The terminal Journal contains an earlier Tickmill-Live connection before switching to Tickmill-Demo. The EA readiness/identity records occur after the DEMO login; do not call the entire Journal a DEMO-only session.
- The settings file was named as EURUSD but its contents identify XAUUSD / PRE-XAUUSD-01. The corrected copy is `pre-xauusd-01.set`; no EURUSD `.set` was supplied.
- Account identifiers, IP addresses and local paths were redacted from the shared Journal. The unredacted terminal screenshot was excluded.

## Strategy and execution boundaries

- **Observer:** v0.4.2 is read-only market-data collection; it is not the execution EA.
- **E0:** one-shot, DEMO-only mechanical harness; it contains no alpha strategy.
- **STR-01 candidate:** returns fail-closed BUY/SELL/FLAT research outcomes; it does not create a TradeIntent or call broker APIs.
- **E2:** independent account-level risk admission and reservation.
- **E1:** broker request, fill, protection, reconciliation and close lifecycle.

A later integrated DEMO EA must connect STR-01 to E2/E1 through typed contracts. The candidate's compile probe does not implement that integration.

## Next acceptance sequence

1. Run `Candidate/STR1_StrategyCandidate_CompileProbe.ex5` from artifact 14597014438 inside the owner's MT5 terminal. Capture the complete Experts output; require `failed=0` and `STR-01 CANDIDATE TESTS: ALL PASSED`. It is synthetic-only and sends no orders.
2. Replay separate Tickmill DEMO EURUSD and XAUUSD captures through STR-01; preserve profile identity and review tick flags per profile.
3. Calibrate per-instrument parameters with chronological/out-of-sample evaluation, executable Bid/Ask costs, expected net edge and protective-stop/exit rules.
4. Complete E0 negative preflight and supervised paired DEMO BUY/SELL lifecycle; complete E1/E2 terminal ledger, restart, concurrency, risk and HALT tests.
5. Only after those gates, build and owner-validate an integrated continuous DEMO EA. A community 48-hour experiment requires a separate approved build, runbook, strict risk limits and explicit owner release approval.

## Release and safety rules

- LIVE execution is **not approved**. A read-only LIVE quote capture does not authorise trading.
- Community distribution and the requested 48-hour community experiment are **not approved**.
- Profitability, positive net expectancy and live execution quality are **not proven**.
- Do not relax fail-closed gates, reuse a Run ID or infer broker permission from compile output or a screenshot.
- Never commit account numbers, passwords, investor passwords, IP addresses, identity documents or unredacted local device paths.
- Keep DEMO and LIVE data separate; do not generalise 17 November LIVE EURUSD tick-flag observations to DEMO or XAUUSD without profile-specific evidence.

## Repository navigation

- [Project documentation](docs/README.md)
- [Current testing protocol](docs/TESTING_PROTOCOL.md)
- [Evidence upload workflow](docs/GITHUB_WORKFLOW.md)
- [Evidence archive](evidence/README.md)
- [Audit records](audit/README.md)
- [STR-01 candidate source and acceptance evidence](https://github.com/Flux-web3/TickScalper/tree/feature/str01-strategy-candidate-v0.1.0/src/STR1_STRATEGY_CANDIDATE_v0.1.0)
- [E0 harness and E1/E2 execution stack](https://github.com/Flux-web3/TickScalper/tree/feature/str01-e0-e1-execution-safety-hardening-v0.1.1)
