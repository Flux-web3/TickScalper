# TickScalper evidence upload workflow

This repository is private. Keep observer, owner execution and community tester evidence in separate workstreams. An uploaded file is evidence received, not proof that an acceptance gate passed.

## 1. Community registration and release boundary

New community testers who need a Tickmill account must begin registration through the supplied Introducing Broker link:

https://my.tickmill.com?utm_campaign=ib_link&utm_content=IB63002520&utm_medium=Open+Account&utm_source=link&lp=https%3a%2f%2fmy.tickmill.com%2fen%2fsign-up

Do not remove or rewrite its parameters. Explain that IB attribution may support the project owner's partnership; do not promise rebates or benefits. Existing clients must not create duplicate accounts to force attribution.

Follow [Tickmill Community Tester Onboarding](COMMUNITY_TESTER_ONBOARDING_TICKMILL_IB.md) for account setup. Tickmill determines eligibility, account type and jurisdictional requirements.

**Community execution is closed.** PR #15 is a research candidate, not an EA; E0 is an owner-only harness. Do not distribute, install or arm development builds. A separate integrated DEMO EA, exact binaries/hashes, tester runbook and owner release approval are required before any community experiment.

## 2. Keep evidence tracks distinct

| Evidence track | Contents | Destination |
|---|---|---|
| Read-only observer | Seven observer CSVs, source-run metadata, export reconciliation and observer Experts/Journal logs | `evidence/<TESTER-ID>/<RUN-ID>/` and dated observer subfolders |
| E0 owner execution harness | One events CSV and one summary CSV per Run ID, matching `.set`, Experts/Journal evidence | `evidence/project-owner/TICKSCALPER DEMO PREFLIGHT/runtime-execution-e0/T_<TESTER-ID>/` |
| Compile / native tests | Full MetaEditor logs, terminal/MetaEditor versions, source revision, EX5 hashes, native Experts output | `evidence/project-owner/compilation/` and `evidence/project-owner/native-tests/` |
| Historical runtime archive | Immutable prior Exness/observer captures and reconciliation | Existing dated subfolders under `evidence/project-owner/runtime-smoke-test/` |

Do not request the observer's seven CSVs from E0. The E0 harness emits a different two-CSV schema.

## 3. E0 owner evidence naming and required files

The E0 producer creates one folder per Tester ID and writes files named with each unique Run ID. Keep both symbols in the same Tester-ID folder when that matches the source output; do not invent an extra Run-ID directory.

Example:

```text
evidence/project-owner/TICKSCALPER DEMO PREFLIGHT/runtime-execution-e0/
├── 20261120.log
├── 20261120 (2).log
├── pre-xauusd-01.set
└── T_OWNER-001/
    ├── STR1_EXEC_PRE-EURUSD-01_events.csv
    ├── STR1_EXEC_PRE-EURUSD-01_summary.csv
    ├── STR1_EXEC_PRE-XAUUSD-01_events.csv
    └── STR1_EXEC_PRE-XAUUSD-01_summary.csv
```

For each Run ID, retain the exact original events/summary CSV pair and matching chart `.set`. CSVs belong in the producer-created `T_<TESTER-ID>` folder; owner-provided `.set`, Experts and Journal logs may sit in the evidence root as shown above. The settings filename, `InpExpectedSymbol`, `InpRunId`, CSV filenames and CSV contents must agree. Check internal values before correcting a misnamed settings file.

Attach complete Experts and relevant Journal logs. Journal logs may include account identifiers, IPs or local paths; redact those fields from the shared copy while preserving relevant timestamps, profile transitions, EA load lines and errors. Keep unredacted originals private.

Screenshots are optional. Redact account/login identifiers from the terminal title, account panel, chart and status bar before uploading. Do not upload an unredacted screenshot because the repository is private.

### E0 unarmed preflight success criteria

- Experts output contains `READY_UNARMED` and the expected exact symbol.
- Identity output contains the expected Tickmill company/server and `mode=DEMO`.
- Summary contains `result=NOT_ARMED_NO_TRADE` and `arm_execution=false`.
- Event sequence and summary identity match Tester ID and Run ID.
- Order/deal/position tickets and requested/filled volume are zero; no order request was sent.
- Terminal/MetaEditor builds, source commit and EX5 SHA-256 are captured separately. If the hash or source revision is absent, binary provenance remains unverified.

A successful unarmed preflight does not prove negative tests, broker order execution, fills, closes, E1/E2 runtime, strategy quality or profitability.

## 4. Read-only observer evidence

Keep each observer session in its own Tester ID / Run ID location and schema. Preserve all seven original observer CSVs exactly as generated; do not edit, merge, sort or open-and-resave them. Include completed session metadata, exact source/build identifiers, full Experts/Journal logs and redacted screenshots where needed.

A source-to-export comparison must use the same broker profile, symbol, interval and CopyTicks mode. An INCOMPLETE or unreviewed discrepancy is not PASS.

## 5. Upload procedure

1. Confirm the destination is the private `Flux-web3/TickScalper` repository.
2. Navigate to the correct evidence track and Tester-ID/Run-ID location.
3. Select **Add file → Upload files**.
4. Check filenames, internal symbol/Run IDs, schema headers and privacy redactions.
5. Commit each independent capture as its own evidence change; do not combine testers or unrelated sessions.
6. Record omissions explicitly. Never manufacture empty CSVs or placeholder output.

Example commit message: `Add OWNER-001 PRE-XAUUSD-01 unarmed Tickmill DEMO evidence`.

## 6. Review and security

Reviewers reconcile file presence, schema, row/event counts, event sequencing, Tester ID, Run ID, exact symbol, build ID, account mode/server, summary/event agreement, tickets and order state. They also verify build provenance, hashes, terminal/compiler versions, timestamp domains and privacy redactions.

A passing upload or green source-policy check is not a passing native test or broker runtime test. Use distinct labels: PASS, INCOMPLETE, FAIL, NOT RUN and NOT APPROVED.

Never commit MT5 passwords, investor passwords, full account/login identifiers, identity documents, IP addresses, API tokens or private local device paths. Do not put secrets in screenshots, logs, settings, filenames or commit messages. See [SECURITY.md](../SECURITY.md).
