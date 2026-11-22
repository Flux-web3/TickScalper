# GitHub upload workflow for testers and project owner

Use this repository instead of attaching large evidence bundles in chat.

## Community tester registration — mandatory Tickmill IB-link step

**Priority: very high.** For every new community tester who needs a Tickmill account for this project, start registration through the project owner's exact Tickmill IB/referral URL before entering account details:

https://my.tickmill.com?utm_campaign=ib_link&utm_content=IB63002520&utm_medium=Open+Account&utm_source=link&lp=https%3a%2f%2fmy.tickmill.com%2fen%2fsign-up

Do not remove, rewrite, shorten or replace the query parameters. Do not substitute a generic Tickmill sign-up URL.

The dedicated step-by-step guide is [Tickmill Community Tester Onboarding — IB Registration & DEMO Setup](COMMUNITY_TESTER_ONBOARDING_TICKMILL_IB.md). Use that guide as the community-facing source of truth.

### Tester registration and MT5 DEMO setup

1. Open the exact IB link above and complete Tickmill Client Area registration. This is an Introducing Broker referral link; testers should be told that account attribution may support the project owner's IB partnership. Do not promise a specific rebate, discount or account benefit unless Tickmill confirms the applicable terms.
2. Complete any identity/profile verification requested by Tickmill. Requirements, approval and account availability are determined by Tickmill and the tester's jurisdiction.
3. Create a **MetaTrader 5 DEMO** trading account in the Tickmill Client Area. Do not create or fund a LIVE account for this testing round.
4. Download MT5 using the official Tickmill-provided platform route or the official MetaTrader distribution.
5. In MT5, use **File → Login to Trade Account**, enter the DEMO account number and password, and select the exact **Tickmill-Demo** server.
6. Confirm the terminal is connected to Tickmill-Demo and the account mode is DEMO before installing or attaching any project EA. A DEMO account number or server must not be inferred from a screenshot or assumed from the terminal title.
7. In Market Watch, enable both **EURUSD** and **XAUUSD** (gold). Use the exact symbol text shown by the tester's account, including any suffix. Do not substitute ZAUUSD for canonical XAUUSD unless Tickmill's own Market Watch explicitly names it that way.
8. Keep the MT5 terminal and account credentials private. Never send passwords, investor passwords, full account numbers or identity documents to the project team. Evidence must redact account/login identifiers.
9. Wait for a project-approved compiled EA package and version-specific instructions. Do not install the current development-source harness or enable automated trading merely because a source ZIP or GitHub branch exists.

**Existing Tickmill clients:** do not create duplicate profiles to force referral attribution. Check with Tickmill support/Client Area whether the existing client relationship can be associated with the IB. The supplied referral URL should be used as the starting point for new registrations; attribution is not claimed as confirmed until the tester/IB records can verify it.

Tickmill's public demo guide describes the sequence as completing the form, downloading the platform, connecting to the Demo server and logging in. The platform's actual available account types, server label and onboarding requirements remain subject to Tickmill's current Client Area and jurisdictional checks.

## Before uploading

1. Confirm you are uploading to the private repository `Flux-web3/TickScalper`.
2. Use the folder pattern `evidence/<TESTER-ID>/<RUN-ID>/`.
3. Copy the seven original CSVs into that run folder without renaming, editing, opening-and-resaving or merging them.
4. Add the completed `session-metadata.md` from `evidence/_TEMPLATE/`.
5. Add the complete MT5 Experts log as a text file.
6. Redact account numbers and personal details from screenshots. Never upload credentials or account login numbers.
7. Commit each capture as its own evidence change. Do not put two testers' runs into one directory.

## Project-owner evidence paths

- Compile logs: `evidence/project-owner/compilation/`
- Native-test result and full Experts output: `evidence/project-owner/native-tests/`
- Runtime smoke-test evidence: `evidence/project-owner/runtime-smoke-test/`

## Naming

Use the platform-generated original filenames for CSVs. For supporting files, use descriptive names, for example:

- `compile-ea-2026-11-13.txt`
- `compile-exporter-2026-11-13.txt`
- `compile-native-tests-2026-11-13.txt`
- `native-tests-experts-2026-11-13.txt`
- `runtime-experts-2026-11-13.txt`
- `session-metadata.md`

Do not rename source CSVs, as original names and run IDs are part of traceability.

## Upload using the GitHub website

1. Open [the private TickScalper repository](https://github.com/Flux-web3/TickScalper).
2. Navigate to the correct destination folder.
3. Select **Add file → Upload files**.
4. Drag the required files into the upload area.
5. Review the file list and confirm no credentials or personal identifiers are included.
6. Commit the upload with a message that includes the Tester ID and run ID, for example: `Add TESTER-001 Tickmill DEMO EURUSD run RUN-...; upload XAUUSD as its own instrument-specific run folder.`.

If the folder does not yet exist, create it by adding the file at the full path (GitHub creates the directory path when the file is committed).

## What the project owner reviews

The project owner will retrieve the committed files, preserve originals, validate the seven-file set and schemas, inspect event/poll/summary consistency, check hashes and manifest identity, and publish a separate review result under `audit/`.

A successful upload is not the same as a passed technical validation. Do not label a session PASS before it has been reviewed.


---

## E3 integrated observer — owner evidence upload

**Use this section for PR #18's read-only Integrated DEMO Observer v0.1.0.** This is not the E0 order-execution harness. Do not upload E0 event/summary files as a substitute for the E3 observer streams.

Upload each instrument/run separately to:

`evidence/project-owner/runtime-integrated-demo-e3/<TESTER-ID>/<RUN-ID>/`

Each run folder must contain:

1. Original `raw_quotes` CSV.
2. Original `ontick_callbacks` CSV.
3. Original `poll_log` CSV.
4. Original `run_events` CSV.
5. Original `feature_samples` CSV.
6. Original `symbol_snapshot` CSV.
7. Original `run_summary` CSV.
8. Complete MT5 Experts log covering attachment and detachment.
9. Saved EA `.set` input file and `test-notes.txt` recording tester/run IDs, exact broker/server and symbol, account label, terminal build, date/time, source commit and EX5 SHA-256.
10. Screenshot showing the exact chart symbol and final observer status, with account login and personal/device identifiers hidden.

Use one folder for EURUSD and another for XAUUSD, each with a unique, never-reused Run ID. Preserve CSV bytes and generated filenames; do not merge runs or edit/re-save source data. Do not upload account numbers, passwords, investor credentials, public IPs, personal information or private terminal paths. If any log exposes these values, keep the original private and upload only a sanitised copy with a note that redaction was applied.

The project owner reviews source/EX5 provenance, seven-file presence and schemas, row counts, timestamps, cursor/collector status, callback and quote-age semantics, queue/write/flush counters, final run disposition and the no-order boundary. An upload is not a PASS. Failed/partial captures remain explicitly FAILED or INCOMPLETE.

**Never enable research-signal evaluation, E0 execution or LIVE use as part of this data-only upload.**

---

## E0 Tickmill DEMO execution preflight — owner evidence upload

**Use this section for the current E0 execution-harness test. It is different from the read-only observer workflow above.** The observer's seven CSV files (`raw_quotes.csv`, `feature_samples.csv`, etc.) are not produced by this E0 harness and must not be requested for this test.

### Exact GitHub destination

Upload each instrument/run separately to:

`evidence/project-owner/runtime-execution-e0/<TESTER-ID>/<RUN-ID>/`

Example:

- `evidence/project-owner/runtime-execution-e0/OWNER-001/PRE-EURUSD-01/`
- `evidence/project-owner/runtime-execution-e0/OWNER-001/PRE-XAUUSD-01/`

Use one pseudonymous Tester ID for the operator and a different, never-reused Run ID for each chart attach. Keep EURUSD and XAUUSD in separate folders.

### Files required in each run folder

1. The original `STR1_EXEC_<RunID>_events.csv`.
2. The original `STR1_EXEC_<RunID>_summary.csv`.
3. The saved MT5 EA input file (`.set`) for that exact chart/run.
4. The complete MT5 **Experts** log for the attach and removal.
5. The complete MT5 **Journal** log for the same period.
6. A screenshot showing the chart symbol and the `READY_UNARMED` / identity messages. Hide the account number and any personal details.
7. A short `test-notes.txt` with the terminal build, exact Market Watch symbol (including suffix), Tester ID, Run ID, date/time and the result: `READY_UNARMED` or the exact error.

Do not rename, edit, re-save or combine the two original CSVs. Keep the original files unchanged. If a log or screenshot exposes an account/login number, make a redacted copy for upload and keep the unredacted original private. Never upload passwords, investor passwords, identity documents or credentials.

### Upload steps

1. Open the private [TickScalper GitHub repository](https://github.com/Flux-web3/TickScalper).
2. Open the `evidence/project-owner/runtime-execution-e0/` folder and create your Tester ID and Run ID folders.
3. Choose **Add file → Upload files**.
4. Upload the six items listed above for that one run.
5. Commit the upload with a message such as `Add OWNER-001 PRE-EURUSD-01 unarmed Tickmill DEMO preflight`.
6. Repeat separately for XAUUSD with its own Run ID and folder.

If the destination folders do not exist yet, create the directory path with the first uploaded file, then upload the remaining files into that same run folder.

### What counts as a successful first preflight

The Experts log must show `READY_UNARMED`; the summary must show `result=NOT_ARMED_NO_TRADE` and `arm_execution=false`. There must be **no order, deal or position** created. If the company, server, DEMO mode or exact symbol does not match, stop and upload the failure evidence. Do not change the account/server checks to make the EA load.

**Do not arm BUY/SELL orders during this first preflight.** The project owner must review both instrument profiles and approve account-specific risk, stop, spread, commission, fee, slippage and margin inputs before the next stage.

