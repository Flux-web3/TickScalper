# STR-01 v0.4.1 Tickmill DEMO successor — source pivot review

**Review date:** 15 November 2026  
**Branch:** `feature/str01-v0.4.1-tickmill-demo`  
**Build ID:** `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`  
**Disposition:** Full static source/schema audit PASS for the checks listed in the linked audit report; MetaEditor, native MT5 and Tickmill runtime gates NOT RUN. This is not a release approval.

**Detailed audit:** [STATIC_SOURCE_AUDIT_2026-11-15.md](STATIC_SOURCE_AUDIT_2026-11-15.md).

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
| Native `Check()` assertions | 150 |
| Native test functions | 20 |
| Test functions not invoked by `OnStart()` | 0 |
| Exness-specific strings in the 13 active source/include files | 0 |
| Forbidden order/position API matches in observer EA/exporter | 0 |

The profile gate accepts only `TICKMILL_DEMO`. REAL, CONTEST, unselected and unsupported profile values fail closed. Exact `InpExpectedCompany` and `InpExpectedServer` inputs are mandatory and compared with the terminal's `ACCOUNT_COMPANY` and `ACCOUNT_SERVER` values (case-insensitive after trimming). The company must also pass the Tickmill brand-token check; the account must be DEMO; the EURUSD-family symbol prefix is validated.

The EA and exporter remain read-only. The scan found no `OrderSend`, `OrderSendAsync`, `OrderModify`, `OrderDelete`, `PositionOpen`, `PositionClose`, `CTrade`, `MqlTradeRequest` or `MqlTradeResult` references in those files.

## 3. Version and scope identity

- Build ID: `STR1_OBSERVER_0.4.1_TICKMILL_DEMO`.
- CSV schema: `STR1_SCHEMA_4.0`; field structure remains unchanged.
- Broker: Tickmill DEMO only.
- Initial symbol family: EURUSD; exact suffix must be pinned in the terminal and recorded.
- Output folder: `TickScalper/STR1_v0.4.1_Tickmill`.
- Exporter folder: `TickScalper/STR1_v0.4.1_Tickmill/export`.

The active source path is `src/STR1_v0.4.1/`; the original v0.4.0 tree remains preserved as historical source lineage. No v0.4.0 Exness runtime occurred.

## 4. Outstanding gates

- MetaEditor compile of the EA, exporter and native-test script: NOT RUN.
- Native execution of all 150 assertions: NOT RUN.
- Tickmill DEMO initialization/profile capture: NOT RUN.
- 45–60 minute capture and historical CopyTicksRange reconciliation: NOT RUN.
- Controlled DEMO recovery, disconnect/reconnect, split and retry validation: NOT RUN.
- EX5 binary, source/EX5 SHA-256 provenance and immutable release package: NOT AVAILABLE.
- Full row-writer/header schema audit: independently rechecked in the follow-on audit; all ten writer/header widths and schema-width assertions match.
- Community and live approval: NOT APPROVED.

Static checks do not establish that MetaEditor accepts the source or that the observer behaves correctly at runtime. Do not install, distribute or run on a live account. Keep MT5 Algo Trading OFF and the EA's Allow Algo Trading setting unchecked.
