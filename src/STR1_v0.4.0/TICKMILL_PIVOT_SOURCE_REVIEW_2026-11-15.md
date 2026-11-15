# STR-01 v0.4.1 Tickmill DEMO successor — source pivot review

**Review date:** 15 November 2026  
**Branch:** `feature/str01-v0.4.1-tickmill-demo`  
**Build ID:** `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`  
**Disposition:** Broker-profile/source-scope review PASS; MetaEditor, native MT5 and Tickmill runtime gates NOT RUN. This is not a release approval.

## 1. Corrected v0.4 history

The owner confirms that the v0.4.0 observer was never run on Exness DEMO. No v0.4 Exness runtime evidence exists. The old Exness-only runtime plan has been superseded. v0.3.0 Exness DEMO evidence remains a separate immutable historical data set.

This successor reuses the reviewed connection-aware collector, frozen-range recovery, bounded CopyTicksRange arrays, millisecond-safe splitting, cursor-prefix reconciliation and side-specific flag/value telemetry from the v0.4.0 source lineage.

## 2. Source review results

| Check | Result |
|---|---:|
| MQL5 source/include files scanned | 13 |
| Unbalanced delimiters / unterminated strings or comments | 0 |
| Project-local include references | 27 |
| Unresolved project-local includes | 0 |
| Distinct custom `Str1*` call names | 40 |
| Missing custom `Str1*` definitions | 0 |
| EA `g_*` references | 113 |
| Matching EA `g_*` declarations | 113 |
| Native `Check()` assertions | 115 |
| Native test functions | 18 |
| Test functions not invoked by `OnStart()` | 0 |
| Exness-specific strings in the 13 active source/include files | 0 |
| Forbidden order/position API matches in observer EA/exporter | 0 |

The profile gate accepts only `TICKMILL_DEMO`. REAL, CONTEST, unselected and unsupported profile values fail closed. The exact company and server inputs are mandatory and compared with the terminal's `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` values. The company must match exactly (case-insensitive) and pass the Tickmill brand-token check; the account must be DEMO; the EURUSD-family symbol prefix is validated.

The EA and exporter remain read-only. The scan found no `OrderSend`, `OrderSendAsync`, `OrderModify`, `OrderDelete`, `PositionOpen`, `PositionClose`, `CTrade`, `MqlTradeRequest` or `MqlTradeResult` references in those files.

## 3. Version and scope identity

- Build ID: `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`.
- CSV schema: `STR1_SCHEMA_4.0`; field structure remains unchanged.
- Broker: Tickmill DEMO only.
- Initial symbol family: EURUSD; exact suffix must be pinned in the terminal and recorded.
- Output folder: `TickScalper/STR1_v0.4.1_Tickmill`.
- Exporter folder: `TickScalper/STR1_v0.4.1_Tickmill/export`.

The source path remains `src/STR1_v0.4.0/` as an inherited lineage directory. The active branch and build ID identify the Tickmill successor. This directory-name debt must not be interpreted as a v0.4 Exness runtime.

## 4. Outstanding gates

- MetaEditor compile of the EA, exporter and native-test script: NOT RUN.
- Native execution of all 117 assertions: NOT RUN.
- Tickmill DEMO initialization/profile capture: NOT RUN.
- 45–60 minute capture and historical CopyTicksRange reconciliation: NOT RUN.
- Controlled DEMO recovery, disconnect/reconnect, split and retry validation: NOT RUN.
- EX5 binary, source/EX5 SHA-256 provenance and immutable release package: NOT AVAILABLE.
- Full row-writer/header schema audit for the successor: not rerun as part of this broker-profile pivot review; writer/header modules were not modified from the parent source snapshot.
- Community and live approval: NOT APPROVED.

Static checks do not establish that MetaEditor accepts the source or that the observer behaves correctly at runtime. Do not install, distribute or run on a live account. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading setting unchecked.
