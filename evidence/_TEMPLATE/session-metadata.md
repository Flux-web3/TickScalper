# STR-01 session metadata

Complete one copy for each capture run. Save it beside that run's original CSV files as `session-metadata.md`.

## Identity and build

- Tester ID: `TESTER-___`
- EA run ID (copy exactly from the original files/log):
- Build ID: `STR1_OBSERVER_0.3.0`
- Schema version: `STR1_SCHEMA_3.0`
- Package filename: `TickScalper_STR1_v0.3.0_R2_ExnessRound.zip`
- Package ZIP SHA-256: `649bf367c308833d4f3db5d6d94bfea0cc00cb3896a509085a217ce3e7da9f64`

## Broker and terminal

- Broker profile: `EXNESS_DEMO`
- Account type label: `Standard Demo`
- Exact MT5 server name:
- Exact chart symbol (including suffix, if any): `EURUSD`
- MT5 terminal build:
- MetaEditor build:
- PC timezone label:
- Windows automatic time sync confirmed ON? `Yes / No`

Do not enter the MT5 login number, account number, account holder name or any password.

## Capture window

- Market session label (Asia quiet / London / London–New York overlap / late New York / rollover):
- Start timestamp with timezone:
- End timestamp with timezone:
- Approximate duration in minutes:
- Did the EA reach `ARMED`? `Yes / No`
- Did the session end with normal `SESSION_STOP`? `Yes / No / Unknown`
- Any interruption, warning or refusal message:

## Compile and native-test evidence

- EA compile result: `0 errors, 0 warnings / Other`
- Exporter compile result: `0 errors, 0 warnings / Other`
- Native-test script compile result: `0 errors, 0 warnings / Other`
- Native test result (copy exact output):
- Compile log filenames:
- Full native-test Experts log filename:

## Files present

Mark each original file as present or missing; do not create substitute files.

- [ ] `_run_events.csv`
- [ ] `_raw_quotes.csv`
- [ ] `_ontick_callbacks.csv`
- [ ] `_feature_samples.csv`
- [ ] `_poll_log.csv`
- [ ] `_symbol_snapshot.csv`
- [ ] `_run_summary.csv`
- [ ] Full MT5 Experts log

## Notes

- Anything unusual about connectivity, terminal restarts, symbol suffix or data collection:
