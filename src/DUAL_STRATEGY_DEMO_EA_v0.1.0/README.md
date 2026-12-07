# TickScalper Dual Strategy DEMO EA v0.1.0

Private owner-test EA containing independently switchable STR-01 tick momentum and STR-02 session-conditioned M1 momentum. Each strategy owns its Magic Number, entry cooldown and positions; both use the shared E1/E2 risk and execution layer.

## Safety

- Tickmill-Demo server and DEMO account mode only; hedging accounts only.
- EURUSD/XAUUSD symbol families only, including broker suffixes.
- Master trading defaults OFF. Risk and cost confirmations and a shared future server-time start are required on both chart instances.
- Maximum requested volume is 0.01 lots per entry; account margin-use cap is 4%; maximum position count is four.
- The login allowlist and local signed licence are bypassed only in this private test EA. Other builds retain their access checks.
- Strategy thresholds, session window and ATR exits are provisional. No profitability claim is established.

## Current audit status

The source audit corrected STR-02's displacement/lookback interval mismatch and aligned its quote-age gate with `InpMaxQuoteAgeSeconds`. Regression assertions cover both changes. The corrected source revision still requires a fresh native MetaEditor build and artifact/hash verification. Do not install the earlier EX5 from build run 47878669600.

See the [owner test guide](OWNER_TEST_GUIDE.md) and [PR #19](https://github.com/Flux-web3/TickScalper/pull/19). No LIVE use or community distribution is approved.
