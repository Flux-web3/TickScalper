# GitHub upload workflow for testers and project owner

Use this repository instead of attaching large evidence bundles in chat.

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
6. Commit the upload with a message that includes the Tester ID and run ID, for example: `Add TESTER-001 Exness DEMO run RUN-...`.

If the folder does not yet exist, create it by adding the file at the full path (GitHub creates the directory path when the file is committed).

## What the project owner reviews

The project owner will retrieve the committed files, preserve originals, validate the seven-file set and schemas, inspect event/poll/summary consistency, check hashes and manifest identity, and publish a separate review result under `audit/`.

A successful upload is not the same as a passed technical validation. Do not label a session PASS before it has been reviewed.
