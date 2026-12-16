# E1 — Tickmill broker profile probe

**Purpose:** capture the exact Tickmill DEMO account mode and EURUSD/XAUUSD symbol execution contracts before integrating or arming the reusable execution adapter.

This is a diagnostic build only. It does not create a TradeIntent or risk reservation and cannot submit, modify or close an order. It does not change E0's one-shot lock, E0 files, account risk state or existing v1.1.5 HALT state.

## Why this probe comes first

The previous E1/E2 candidate is not copied directly because it was stacked on an older E0 baseline, included a hard-coded login allowlist, and refused Market/Exchange execution for new entries. The account in the current E0 test is not verified against that allowlist. We will not embed account login identifiers in public source.

The new E1 profile probe captures the live broker execution mode and filling flags. It does not assume that the account's successful E0 market order proves which SYMBOL_TRADE_EXEMODE applies to either symbol.

## Build output

The native MetaEditor workflow compiles:

src/TickScalper_E1_ProfileProbe/MQL5/Scripts/TickScalper_E1_BrokerProfileProbe.mq5

The artifact includes the MQ5 source, compiled EX5, compiler log, source hash, EX5 hash, build environment and source-policy test result.

## Owner procedure

1. Keep MT5 global Algo Trading OFF. The probe does not need it.
2. Do not attach E0 again, reset the E0 one-shot lock, change its magic number, clear the v1.1.5 XAUUSD HALT, or reset either EA's risk state.
3. In MT5, open File → Open Data Folder, then navigate to MQL5/Scripts/TickScalper/.
4. Copy TickScalper_E1_BrokerProfileProbe.ex5 there. Keep the MQ5 source beside the binary for audit.
5. In Navigator, right-click Scripts → Refresh. Run TickScalper_E1_BrokerProfileProbe on any chart once.
6. Keep the input symbols as EURUSD and XAUUSD unless the Market Watch names have an exact broker suffix. If a suffix exists, change the inputs to the exact Market Watch names before running.
7. Read the Experts tab and capture all lines beginning TICKSCALPER E1 PROFILE. No chart screenshot is required.
8. Share the profile lines. Redact any account login if MT5 adds it to unrelated surrounding logs; the probe itself does not print the login.

## What must be checked

- Account mode is DEMO and margin mode is RETAIL_HEDGING.
- EURUSD and XAUUSD have FULL trade mode.
- The exact execution mode for each symbol: REQUEST, INSTANT, MARKET or EXCHANGE.
- Supported filling flags, order flags and server-side SL support.
- Point, digits, tick size/value, contract size and volume min/max/step.
- Broker minimum stop distance and freeze level.
- Tick availability and spread at the time the probe runs.

## Safety boundary

Do not use this build to place a test trade. It contains no trade-submission or position-mutation calls. A passing profile output is not execution acceptance, does not arm E1/E2 and does not authorize STR-01/STR-02 integration or LIVE trading.
