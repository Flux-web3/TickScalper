# STR-01 v0.4.2 inputs and static source audit

**Initial audit:** 16 November 2026  
**Final source re-audit:** 17 November 2026  
**Branch:** `feature/str01-v0.4.2-inputs-dropdown`  
**Source revision audited:** `ad6e26c1ba1be38512d056a91b272b95c9ec1180`  
**Source tree:** `src/STR1_v0.4.2/MQL5/`  
**Build ID:** `STR1_OBSERVER_0.4.2_TICKMILL_READONLY`  
**Schema:** `STR1_SCHEMA_4.2`  
**Disposition:** Static source and schema audit PASS. MetaEditor compile, native MT5 execution and Tickmill runtime remain NOT RUN. This is not release approval.

## 1. Requested input redesign

| Input | v0.4.2 behaviour |
|---|---|
| Account Company | Removed as a manual input. Read automatically from `ACCOUNT_COMPANY`; reject unavailable/non-Tickmill company; continue recording the actual value. |
| Account Server | Dropdown: `Tickmill-Demo`, `Tickmill-Live`, or `live.mt5tickmill.com` (live host). Validate the selected value against actual `ACCOUNT_SERVER`. When the DNS alias is selected, accept the canonical `Tickmill-Live` server or the literal hostname. |
| Account Label | Dropdown: `Raw Demo`, `Raw Live`, `Classic Demo`, or `Classic Live`. Required declared metadata; DEMO/LIVE component must match Broker Profile. |
| Broker Profile | Existing mandatory DEMO/LIVE dropdown remains. Actual account mode must match it. |

MQL5 user-defined enum inputs are displayed as dropdown lists. Enum member comments provide the displayed option labels; the choices are compiled into the EA and do not dynamically populate from the broker's server list. See the [MQL5 Input Variables reference](https://www.mql5.com/en/docs/basis/variables/inputvariables).

Tickmill's account emails identify `Tickmill-Demo` for the demo account and `Tickmill-Live` or `live.mt5tickmill.com` for the live connection. MQL5 exposes the connected account company and server through `AccountInfoString(ACCOUNT_COMPANY)` and `AccountInfoString(ACCOUNT_SERVER)`; those actual values remain the source for validation and telemetry. See [AccountInfoString](https://www.mql5.com/en/docs/account/accountinfostring).

Raw/Classic is declared metadata, not a verified broker field. Standard MT5 account string properties include account name, server, currency and company; account mode is DEMO/CONTEST/REAL. They do not expose Tickmill's Raw/Classic product label. The dropdown therefore records the user's declared account label, while its DEMO/LIVE component is checked against the separate Broker Profile. See [MQL5 Account Properties](https://www.mql5.com/en/docs/constants/environment_state/accountinformation).

## 2. Static source results

| Check | Result |
|---|---:|
| Active MQL5 source/include files scanned | 13 |
| Lexical delimiter/string/comment issues | 0 |
| Include directives | 29 |
| Distinct project-local include paths | 10 |
| Unresolved local includes | 0 |
| Distinct custom `Str1*` call names | 45 |
| Matching custom `Str1*` definitions | 45 |
| Missing custom `Str1*` definitions | 0 |
| EA `g_*` references | 113 |
| Matching EA `g_*` declarations | 113 |
| Missing EA global declarations | 0 |
| Native test functions | 21 |
| Test functions invoked by `OnStart()` | 21 |
| Source-authored native `Check()` assertions | 170 |
| Manual company/server input references in active MQL5 source | 0 |
| Order/position execution API references in observer/exporter | 0 |
| MQL5 input help comments over 63 characters | 0 (30 checked; longest 61) |

The 170 native assertions are source-authored tests only. They have **not** yet been executed in MT5 for v0.4.2.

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

All ten schema widths also match the expected field-count assertions in `TestSchemaHeaders()`. The observer identity prefix remains 11 fields; the exporter identity prefix remains 10 fields. Snapshot rows record the selected account label and selected server option, while the actual company/server continue to be recorded in the account section. The schema version is incremented to 4.2 to keep this metadata semantics separate from v0.4.1.

## 4. Profile, company and server guards

- `TICKMILL_DEMO` requires `ACCOUNT_TRADE_MODE_DEMO`.
- `TICKMILL_LIVE` requires `ACCOUNT_TRADE_MODE_REAL`.
- An unset or unknown Broker Profile is rejected.
- `ACCOUNT_COMPANY` must be available and contain the Tickmill brand token. There is no manually entered company pin.
- The Account Server selection must be set and match the actual terminal server under the defined live DNS alias rule.
- `Tickmill-Demo` is confined to the DEMO profile. `Tickmill-Live` and the `live.mt5tickmill.com` alias are confined to the LIVE profile.
- A profile/server mismatch, non-Tickmill company, non-EURUSD symbol or wrong actual account mode is rejected.
- The Account Label must be set; its DEMO/LIVE part must match the separate Broker Profile.
- Both DEMO and LIVE remain supported. LIVE is the primary project data-collection profile; DEMO remains active for optional, separately labelled captures and later demo execution testing with a separate trade-capable build.

## 5. Input, telemetry and path checks

- No `InpExpectedCompany` or `InpExpectedServer` input remains in the active v0.4.2 MQL5 source.
- The EA and exporter automatically read actual `ACCOUNT_COMPANY` and `ACCOUNT_SERVER`.
- The Account Label dropdown returns `Raw Demo`, `Raw Live`, `Classic Demo` or `Classic Live`. It is required and recorded; Raw/Classic remains declared metadata.
- The Account Server dropdown is required and its selected option is recorded. Actual server identity remains in the data identity fields.
- Observer output default and exporter source default both target `TickScalper/STR1_v0.4.2_Tickmill_ReadOnly`.
- Export output and native-test scratch paths are versioned to v0.4.2 to prevent file collisions with v0.4.1 artefacts.
- EA and exporter call the same `Str1ValidateBrokerProfile()` implementation.
- All input-help comments fit within the documented MQL5 63-character limit.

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
| v0.4.2 EX5 SHA-256 provenance | NOT AVAILABLE | Three v0.4.2 hashes tied to the approved source revision |
| Tester release | NOT APPROVED | Explicit owner approval and exact hashed binaries |

## 8. Audit conclusion

At source revision `ad6e26c1ba1be38512d056a91b272b95c9ec1180`, the v0.4.2 source tree is statically consistent at lexical, include, custom-function, global-reference, native-test-invocation, CSV-width, profile-guard, input-comment and read-only API-scan levels. The manual company input has been removed without removing automatic company validation or company telemetry. Account Label and Account Server are now enum dropdowns.

The candidate is ready for MetaEditor compilation and in-terminal native testing, **not** for Tickmill runtime use or tester distribution. The exporter can report `COMPLETE`, but that is not a source-vs-export reconciliation PASS. The separate `Tools/validate_capture_bundle.py` referenced in earlier source comments is not present in the v0.4.2 branch tree or the v0.4.1 base tree. An independently executable validator and its exact location/version must be supplied or implemented before the reconciliation gate can close. v0.4.1 binaries and hashes do not apply to v0.4.2.
