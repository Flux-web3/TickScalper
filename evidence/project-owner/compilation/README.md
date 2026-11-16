# STR-01 v0.4.1 compilation and hash evidence

**Candidate:** `STR1_OBSERVER_0.4.1_TICKMILL_READONLY` · **Schema:** `STR1_SCHEMA_4.1`  
**Intended source commit:** `1eaf63e0bf47e73e53c6a979626c7ea71fee5d51`  
**Evidence date:** 16 November 2026

## Compilation — screenshot-backed PASS

- [Screenshot (255)](./Screenshot%20(255).png) — `TickScalper_STR1.mq5`: **0 errors, 0 warnings**.
- [Screenshot (256)](./Screenshot%20(256).png) — `STR1_CopyTicksRange_Export.mq5`: **0 errors, 0 warnings**.
- [Screenshot (257)](./Screenshot%20(257).png) — `STR1_NativeTests.mq5`: **0 errors, 0 warnings**.

The screenshots show the v0.4.1 source filenames and successful MetaEditor compile summaries. Full per-file compiler transcripts and the MetaEditor/compiler build number have not yet been supplied.

## Native test — PASS

- [Full MT5 Experts log](./20261116.log): build `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`, schema `STR1_SCHEMA_4.1`, synthetic data only.
- Result: **170 PASS entries, 0 FAIL entries; passed=170 failed=0; ALL PASSED**.
- [Terminal screenshot (258)](./Screenshot%20(258).png) shows the final result. The chart title bar also shows the Tickmill demo account login identifier; this repository is private, but redact that identifier before sharing this screenshot outside the project.

## SHA-256 — command succeeded; full values still outstanding

- [Screenshot (259)](./Screenshot%20(259).png) records the earlier failed attempt: PowerShell was running from `C:\Users\lenovo thinkpad`, so the relative MT5 file paths did not exist there. This was a working-directory/path issue, not an Administrator-permission problem.
- [Screenshot (260)](./Screenshot%20(260).png) records the successful attempt from the MT5 terminal data directory. All three EX5 paths resolved and PowerShell produced a hash for each file.
- **Important:** the screenshot uses `Format-Table -AutoSize`, which shortens the visible hashes with `...`. It does not preserve the complete 64-character SHA-256 values. Do not copy the shortened strings as hashes.

In the same PowerShell window (where `$files` is already defined), run:

```powershell
Get-FileHash $files -Algorithm SHA256 |
  Format-List Path, Hash |
  Out-File "$env:USERPROFILE\Desktop\STR1-v0.4.1-SHA256.txt" -Width 300
notepad "$env:USERPROFILE\Desktop\STR1-v0.4.1-SHA256.txt"
```

Check that the text file contains three complete 64-character hashes and the matching filenames. Upload that text file here. If PowerShell has been closed, recreate `$files` from the MT5 Data Folder root using the three relative paths shown in Screenshot (260), then run the command again.

## Release evidence still needed

1. Full SHA-256 values for all three EX5 files, saved as text and tied to the exact source commit.
2. Full compile transcripts and MetaEditor/compiler build number (recommended provenance record).

The screenshot-backed compilation checks and native-test gate have passed. This does **not** approve tester distribution yet. The exact binaries and their hashes must be identified first. The observer remains read-only; keep MT5 Algo Trading OFF and the EA's Allow Algo Trading permission unchecked.
