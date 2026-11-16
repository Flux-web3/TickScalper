# Project-owner evidence

Keep project-owner platform results separate from community tester runs.

- `compilation/` — v0.4.1 compile screenshots: `Screenshot (255).png` (observer EA), `Screenshot (256).png` (CopyTicksRange exporter), and `Screenshot (257).png` (native-test script). All three show **0 errors, 0 warnings**. `20261116.log` contains the full native-test Experts output with **170 passed, 0 failed**. `Screenshot (260).png` shows the SHA-256 command found all three EX5 files, but PowerShell's table display truncates the hash values; full 64-character hashes still need to be saved as text. See the folder README for details.
- `native-tests/` — full v0.4.1 native-test log is currently stored in `compilation/20261116.log`. The separate native-tests folder README explains this evidence.
- `runtime-smoke-test/TickScalper/STR1_v0.3.0/` — historical v0.3.0 evidence only: three compile screenshots, one 43/0 native-test screenshot, two Exness DEMO runs and four rejected setup-attempt event files. Do not treat it as v0.4.1 evidence.

## Current v0.4.1 evidence status — 16 November 2026

- MetaEditor screenshot evidence: all three source files show 0 errors and 0 warnings.
- Native test: full MT5 Experts log confirms 170 PASS entries, 0 FAIL entries, and `passed=170 failed=0`.
- SHA-256: the latest screenshot confirms all three EX5 paths resolved, but the visible table shortened each hash with ellipses. Capture and upload the full hashes before recording binary provenance.
- Full compile transcripts and the MetaEditor/compiler build number have not yet been supplied.

Do not claim exact source-to-binary provenance or approve a tester release until the full hashes are recorded and tied to the exact source commit/build. Screenshots are evidence of the displayed results, not a complete reproducible build record.
