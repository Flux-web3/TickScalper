# TickScalper — STR-01 Observer

**Current milestone:** STR-01 v0.3.0 R2 — Exness DEMO evidence round  
**Repository visibility:** Private  
**Current instrument:** EURUSD  
**Current broker scope:** Exness Standard MT5 DEMO only

## What this repository contains

This repository is the controlled source and evidence archive for the STR-01 MT5 tick-data observer. The current v0.3.0 deliverable is a **read-only EURUSD market-data observer**. It records tick, callback, polling, feature and run telemetry for research and validation.

It is **not currently an HFT trading bot or an automated trading strategy**. It must not place, modify or close trades. Do not enable MT5 Algo Trading or the EA's Allow Algo Trading permission during any observer test.

## Current test status — 13 November 2026

| Gate | Status | Evidence / note |
|---|---|---|
| MetaEditor compile of EA, exporter and native-test script | Reported passed | Project owner reports 0 errors and 0 warnings for all three programs. Full transcripts and build numbers are still to be committed. |
| In-terminal native tests | Reported passed | Project owner reports `passed=43 failed=0`. Full Experts log is still to be committed. |
| Exness DEMO runtime smoke test | Pending | Must reach `ARMED`, run a 45–60 minute capture, stop normally and produce the seven original CSVs. |
| Community pilot | Not started | Begin with 2–3 trusted testers only after the first controlled Exness capture passes. |
| Tickmill comparison | Deferred | Do not create or use a Tickmill account for this round. |

“Reported passed” means the result was supplied by the project owner in the project conversation; it does not mean the raw logs have already been independently audited in this repository.

## Current release identity

- Package: `TickScalper_STR1_v0.3.0_R2_ExnessRound.zip`
- Build ID: `STR1_OBSERVER_0.3.0`
- Schema: `STR1_SCHEMA_3.0`
- ZIP SHA-256: `649bf367c308833d4f3db5d6d94bfea0cc00cb3896a509085a217ce3e7da9f64`
- Source-tree SHA-256: `b5159ca0d86069bbbb163a6a74df821ec56227ef80e8c848964d26b3646f6e7a`
- Package-tree SHA-256: `ce39ae48cc1386e779e5e65a175d9f965f148f9f5f124442fd8e370504fb9d79`
- The R2 ZIP is a documentation-only reissue of the R2 source. Its archive contained 47 entries.
- The ZIP did **not** contain compiled EX5 files.

See [the release manifest](releases/v0.3.0/R2_ExnessRound/release-manifest.yml) and [release README](releases/v0.3.0/R2_ExnessRound/README.md).

## Repository map

- `docs/` — canonical scope, test workflow and upload instructions.
- `releases/` — immutable release packages, source snapshots, compiled outputs (when available) and release manifests.
- `evidence/project-owner/` — owner-side compile and native-test evidence.
- `evidence/<TESTER-ID>/<RUN-ID>/` — one tester's original files for one capture run.
- `evidence/_TEMPLATE/` — session metadata template.
- `audit/` — validation, reconciliation and review findings.

Start with:
1. [Current testing protocol](docs/TESTING_PROTOCOL.md)
2. [How to upload evidence](docs/GITHUB_WORKFLOW.md)
3. [Evidence directory rules](evidence/README.md)
4. [Security rules](SECURITY.md)

## Canonical project instructions

- [Notion — STR-01 MT5 Setup & First Validation](https://app.notion.com/p/4131ae148ede81ed87e5de61fc5811cd)
- [Notion — STR-01 Stage 1 Data Reality Gate & v0.3 Observer Specification](https://app.notion.com/p/4141ae148ede818fab36d009d3f48c71)

The Notion pages govern tester procedures and acceptance criteria. This repository preserves versioned files and evidence. If they appear to conflict, stop and ask the project owner rather than silently choosing one.

## Safety and privacy

- Use Exness Standard MT5 DEMO only for the current round.
- Use EURUSD only and record the exact chart symbol, including any suffix.
- Keep the MT5 Algo Trading switch OFF and “Allow Algo Trading” unchecked.
- Never upload passwords, investor passwords, account numbers, identity documents, email addresses or private account credentials.
- Use a unique pseudonymous Tester ID, such as `TESTER-001`; do not use a person's name as the ID.
- Preserve original CSVs and logs unchanged. Do not merge sessions or fabricate missing files.
