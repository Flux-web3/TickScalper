# STR-01 v0.4.1 native-test evidence

The v0.4.1 native test was executed in MT5 on 16 November 2026 using synthetic test data only.

- Build: `STR1_OBSERVER_0.4.1_TICKMILL_READONLY`
- Schema: `STR1_SCHEMA_4.1`
- Full Experts log: [`../compilation/20261116.log`](../compilation/20261116.log)
- Result: **170 passed, 0 failed**; all 170 PASS records are present and the log ends with `STR1 NATIVE TESTS: ALL PASSED`.
- Terminal screenshot: [Screenshot (258)](../compilation/Screenshot%20(258).png).
- Compiled file hash evidence: [SHA-256 record](../compilation/STR1-v0.4.1-SHA256.txt).

The test script's source calls 21 test functions from `OnStart()`; the static source audit establishes that coverage. The log records all 170 successful assertions. These are synthetic component tests, not a live observer capture, broker execution test, or proof of strategy profitability.

Screenshot (258) shows a Tickmill demo account login identifier in the MT5 title bar. The GitHub repository is private, but redact the identifier before sharing the screenshot outside the project.
