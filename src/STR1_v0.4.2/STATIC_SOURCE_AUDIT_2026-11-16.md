# STR-01 v0.4.2 inputs and static source audit

**Audit date:** 16 November 2026  
**Branch:** `feature/str01-v0.4.2-inputs-dropdown`  
**Source revision audited:** `032363d2988d4f8d29681ecc01b5055c1a8127b3`  
**Source tree:** `src/STR1_v0.4.2/MQL5/`  
**Build ID:** `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`  
**Schema:** `STR1_SCHEMA_4.2`  
**Disposition:** Static source and schema audit PASS. MetaEditor compile, native MT5 execution and Tickmill runtime remain NOT RUN. This is not release approval.

## 1. Requested input redesign

| Input | v0.4.2 behaviour |
|---|---|
| Account Company | Removed as a manual input. Automatically read from `ACCOUNT_COMPANY`; reject unavailable/non-Tickmill company; continue recording the actual value. |
| Account Server | Dropdown: `Tickmill-Demo`, `Tickmill-Live`, or `live.mt5tickmill.com` (live host). Validate against actual `ACCOUNT_SERVER`. The DNS alias accepts canonical `Tickmill-Live` or the hostname returned by the terminal. |
| Account Label | Dropdown: `Raw Demo`, `Raw Live`, `Classic Demo`, or `Classic Live`; required declared metadata. DEMO/LIVE component must match Broker Profile. |
| Broker Profile | Existing mandatory DEMO/LIVE dropdown remains. The actual account mode must match it. |

The server dropdown options are compile-time enum values. MQL5 enum input parameters are displayed as dropdowns; they do not dynamically populate from the broker's server list. See the [MQL5 input variables reference](https://www.mql5.com/en/docs/basis/variables/inputvariables).

Tickmill's email to the account holder identifies `Tickmill-Demo` for the demo account and `Tickmill-Live` or `live.mt5tickmill.com` for the live account connection. The MQL5 [AccountInfoString reference](https://www.mql5.com/en/docs/account/accountinfostring) documents reading `ACCOUNT_COMPANY` and `ACCOUNT_SERVER`; the actual account company/server remain the source values used for checks and telemetry.

The Raw/Classic component of the account-label dropdown is declared metadata, not a verified broker field: standard MT5 account string properties include account name, server, currency and company, while account mode is DEMO/CONTEST/REAL. The standard account properties do not provide Tickmill's Raw/Classic account product label. The account label's DEMO/LIVE component is validated against the separate Broker Profile. See [MQL5 account properties](https://www.mql5.com/en/docs/constants/environment_state/accountinformation).

## 2. Static source results

| Check | Result |
|---|---:|
| Active MQL5 source/include files scanned | 13 |
| Lexical delimiter/string/comment issues | 0 |
| Include directives | 29 |
| Distinct project-local include paths | 10 |
| Unresolved local includes | 0 |
| Distinct custom `Str1*` call names | 46 |
| Matching custom `Str1*` definitions | 46 |
| Missing custom `Str1*` definitions | 0 |
| EA `g_*` references | 113 |
| Matching EA `g_*` declarations | 113 |
| Missing EA global declarations | 0 |
| Native test functions | 21 |
| Test functions invoked by `OnStart()` | 21 |
| Source-authored native `Check()` assertions | 170 |
| Legacy manual company/server inputs | 0 |
| Order/position execution API references in observer/exporter | 0 |

The 170 native assertions are source-authored tests only. They have not yet been executed in MT5 for v0.4.2.

## 3. CSV writer/header/schema reconciliation

| Stream | Writer fields | Header fields | Result |
|---|---:|---:|---|
| Events | 34 | 34 | PASS |
| Raw quotes | 36 | 36 | PASS |
| OnTick callbacks | 21 | 21 | PASS |
| Feature samples | 41 | 41 | PASS |
| Poll log | 36 | 36 | PASS |
| Symbol snapshot | 16 | 16 | PASS |
| Run summary | 62 | 62 | PASS |
| Export ticks | 23 | 23 | PASS |
| Export chunks | 20 | 20 | PASS |
| Export summary | 23 | 23 | PASS |

The 11-field observer identity prefix is unchanged. The exporter identity prefix remains 10 fields. Snapshot property names now record the selected account type and selected server option; the actual company and server continue to be recorded under the account section. The schema version is incremented to 4.2 to separate the new input/metadata semantics from v0.4.1.

## 4. Profile and server guards

- `TICKMILL_DEMO` requires `ACCOUNT_TRADE_MODE_DEMO`.
- `TICKMILL_LIVE` requires `ACCOUNT_TRADE_MODE_REAL`.
- An unset/unknown broker profile is rejected.
- `ACCOUNT_COMPANY` must be available and contain the Tickmill brand token; there is no manually entered company pin.
- The server selection must be set and match the actual account server. Comparisons are exact/case-sensitive.
- `Tickmill-Demo` is confined to the DEMO profile. `Tickmill-Live` and the `live.mt5tickmill.com` alias are confined to the LIVE profile.
- A profile/server mismatch, non-Tickmill company, non-EURUSD symbol or wrong actual account mode is rejected.
- Both DEMO and LIVE remain supported. LIVE remains the primary project data-collection profile; DEMO remains active for optional separately labelled captures and later demo execution testing with a separate trade-capable build.

## 5. Input/telemetry and path checks

- No `InpExpectedCompany` or `InpExpectedServer` string input remains in the active v0.4.2 source.
- The EA automatically reads actual `ACCOUNT_COMPANY` and `ACCOUNT_SERVER`.
- The Account Label dropdown is required; it returns `Raw Demo`, `Raw Live`, `Classic Demo` or `Classic Live`. Its DEMO/LIVE component must match the separate Broker Profile; Raw/Classic is recorded as declared metadata.
- The Account Server dropdown is required; its selected value is recorded, while actual server identity remains in the account identity fields.
- Observer output default and exporter source default both target `TickScalper/STR1_v0.4.2_Tickmill_ReadOnly`.
- Export output and native-test scratch paths are versioned to v0.4.2 to prevent file collisions with v0.4.1 artefacts.
- The EA and exporter call the same account/profile/server validator.

## 6. Read-only boundary

Static scans of the observer EA and exporter found no references to `OrderSend`, `OrderSendAsync`, `OrderModify`, `OrderDelete`, `PositionOpen`, `PositionClose`, `CTrade`, `MqlTradeRequest`, `MqlTradeResult`, `OrderCheck` or `OrderCalcMargin`.

This is a source-level check only; it does not replace runtime testing. Keep MT5 Algo Trading OFF and leave the EA's Allow Algo Trading checkbox unchecked.

## 7. Gates still open

| Gate | Status | Required evidence |
|---|---|---|
| Static source/include resolution | PASS (static) | This audit |
| CSV writer/header widths | PASS (static) | Ten matching widths |
| MetaEditor observer EA compile | NOT RUN | 0 errors / 0 warnings |
| MetaEditor exporter compile | NOT RUN | 0 errors / 0 warnings |
| MetaEditor native-test compile | NOT RUN | 0 errors / 0 warnings |
| Native MT5 synthetic execution | NOT RUN | 170 passed / 0 failed; full Experts log |
| Tickmill LIVE profile preflight | NOT RUN | Actual company/server/account mode and EURUSD symbol |
| Optional Tickmill DEMO preflight | NOT RUN | Actual company/server/account mode and EURUSD symbol |
| Observer smoke capture | NOT RUN | Clean startup, ARMED state, output files and shutdown |
| 45–60 minute data collection | NOT RUN | Complete source capture, no invalid status |
| CopyTicksRange export/reconciliation | NOT RUN | Profile/run-matched export and reconciliation result |
| EX5 SHA-256 provenance | NOT AVAILABLE | Three v0.4.2 hashes tied to the approved source revision |
| Tester release | NOT APPROVED | Explicit owner approval and exact hashed binaries |

## 8. Audit conclusion

The v0.4.2 source tree is statically consistent at lexical, include, custom-function, global-reference, native-test-invocation, CSV-width, profile-guard and read-only API-scan levels. The manual company input has been removed without removing automatic company validation or company telemetry. Account Label and Account Server are now enum dropdowns. The new candidate is ready for MetaEditor compilation and in-terminal native testing, not for Tickmill runtime use or tester distribution.

The final static audit was rerun after the last v0.4.2 source edit at the source revision recorded above. The v0.4.1 compiled files and hashes do not apply to v0.4.2. v0.4.2 must pass its own compile/native/runtime/hash gates.
