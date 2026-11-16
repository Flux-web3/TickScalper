# v0.4.2 input changes — 16 November 2026

This version responds to the owner request to simplify the STR-01 EA Inputs tab.

## Removed
- Manual `InpExpectedCompany` field.
- Manual `InpExpectedServer` free-text field.

## Added
- `InpAccountServer`: dropdown with Tickmill-Demo, Tickmill-Live and live.mt5tickmill.com (alternative live host). The validator checks this choice against actual `ACCOUNT_SERVER` and ensures the server option is compatible with the selected DEMO/LIVE broker profile.
- `InpAccountTypeLabel`: dropdown with Classic and Raw. The selection is captured as declared account metadata.

## Preserved
- `ACCOUNT_COMPANY` is still read automatically and must identify Tickmill.
- Actual account company and server remain in the 11-field observer identity prefix.
- DEMO and LIVE profile selection and actual account-mode checks remain mandatory.
- LIVE remains primary for project data capture; DEMO remains available as an optional, separately labelled profile.
- The EA and exporter remain read-only.

## Important account-type limitation
MT5 exposes account company, server, currency and account mode through its standard account information properties. It does not expose Tickmill's Raw/Classic account product label through a standard `ACCOUNT_*` property. The dropdown therefore records the type selected by the operator; it must not be described as an automatically verified broker value.

## Compatibility and release
This is a new v0.4.2 source candidate, schema 4.2. It does not alter or invalidate v0.4.1 binaries or their SHA-256 record. Compile, native test, runtime and binary hashes must be generated independently for v0.4.2.
