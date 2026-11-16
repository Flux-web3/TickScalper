# STR-01 v0.4.1 compilation and hash evidence

**Candidate:** `STR1_OBSERVER_0.4.1_TICKMILL_READONLY` · **Schema:** `STR1_SCHEMA_4.1`  
**Intended source commit:** `1eaf63e0bf47e73e53c6a979626c7ea71fee5d51`  
**Evidence date:** 16 November 2026

## Compilation — screenshot-backed PASS

- [Screenshot (255)](./Screenshot%20(255).png) — `TickScalper_STR1.mq5`: **0 errors, 0 warnings**.
- [Screenshot (256)](./Screenshot%20(256).png) — `STR1_CopyTicksRange_Export.mq5`: **0 errors, 0 warnings**.
- [Screenshot (257)](./Screenshot%20(257).png) — `STR1_NativeTests.mq5`: **0 errors, 0 warnings**.

The screenshots show each v0.4.1 source filename and successful MetaEditor compile summary. Full per-file compile transcripts and the MetaEditor/compiler build number have not been supplied; retain them as recommended build-provenance evidence.

## Native test — PASS

- [Full MT5 Experts log](./20261116.log): build `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`, schema `STR1_SCHEMA_4.1`, synthetic data only.
- Result: **170 PASS entries, 0 FAIL entries; passed=170 failed=0; ALL PASSED**.
- [Terminal screenshot (258)](./Screenshot%20(258).png) shows the final result. Its title bar also shows a Tickmill demo account login identifier; redact that identifier before sharing the screenshot outside the project.

## SHA-256 — recorded

The full values below are transcribed from [Screenshot (261)](./Screenshot%20(261).png), which shows the output opened in Notepad with three paths and hashes. Each value is 64 hexadecimal characters.

| Compiled file | SHA-256 |
|---|---|
| `MQL5/Experts/TickScalper_STR1.ex5` | `5D9090BCD9F3304476654D5281C07E8E4D4258F56A99BFB6EFD9FE7DE4FC08A1` |
| `MQL5/Scripts/STR1_CopyTicksRange_Export.ex5` | `6F1248ACAB6CDCA6C7A6C826340117D90CBB4B11313920FFB4A34E25F873C9DF` |
| `MQL5/Scripts/STR1_NativeTests.ex5` | `F0AE896EF423647000B73A1179E298D3A0BB4D95021C5743343CD35587C63099` |

Machine-readable record: [STR1-v0.4.1-SHA256.txt](./STR1-v0.4.1-SHA256.txt).

[Screenshot (259)](./Screenshot%20(259).png) records the earlier failed attempt from the wrong working directory; it was a path issue, not an Administrator-permission problem. [Screenshot (260)](./Screenshot%20(260).png) shows the successful Get-FileHash call but truncated table output. Screenshot (261) is the full-value evidence.

## Provenance and release disposition

The hash screenshot shows the three named EX5 files being hashed from the MT5 terminal's MQL5 data folder. The record associates them with intended source commit `1eaf63e0bf47e73e53c6a979626c7ea71fee5d51`. The EX5 binaries are not included here, and the screenshots do not independently prove which exact Git commit was compiled. Preserve the actual EX5 files with this record; any rebuild requires new hashes.

**Technical compile, native-test and SHA-256 capture gates: PASS (screenshot/log-backed).** Full compiler transcripts and MetaEditor build number remain recommended additional provenance evidence. This evidence does not itself grant tester permission. The owner must explicitly approve the release and distribute these exact hashed binaries. The observer remains read-only; keep MT5 Algo Trading OFF and the EA's Allow Algo Trading permission unchecked.
