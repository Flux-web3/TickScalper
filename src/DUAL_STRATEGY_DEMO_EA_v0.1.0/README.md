# TickScalper Dual Strategy DEMO EA v0.1.0

Private owner-test EA containing independently switchable STR-01 tick momentum and STR-02 session-conditioned M1 momentum. Each strategy owns its Magic Number, entry cooldown and positions; both use the shared E1/E2 risk and execution layer.

## Safety and scope

- Tickmill-Demo server and DEMO account mode only; hedging accounts only.
- EURUSD/XAUUSD symbol families only, including broker suffixes.
- Master trading defaults OFF. Shared risk/cost confirmation and synchronized future server-time start are required on both chart instances.
- Maximum requested volume: 0.01 lots per entry. Account margin-use cap: 4%. Maximum position count: four.
- Login allowlist and local signed licence bypass applies only to this private owner-test EA.
- Strategy thresholds, session window and ATR exits are provisional. No profitability claim is established.

## Audited source and build

- Source commit: `ad68f191bd6c2ccf3b9d78a0713318946d140f5f`.
- Native build: [CI run 47883556510](https://github.com/Flux-web3/TickScalper/actions/runs/47883556510); artifact 16088811563.
- MetaEditor/terminal 5.0.0.6380; 7/7 targets compiled with 0 errors / 0 warnings; 58/58 manifest entries independently verified.
- Dual EA SHA-256: `E5D29A813FD97531AB82985F12483F4C85A5F457563E4B1BC3BD1F2C6754B760`.

## Outstanding risk-control caveat

The E2 daily-loss calculation has now been corrected in source: external cash movements are excluded, unsupported corrections/cancelled trades fail closed, and only negative floating PnL is added so open gains cannot offset realised losses. Floating losses from older positions are included conservatively. The daily-loss currency threshold remains fixed from equity at first policy binding; it does not automatically recalculate each broker day. The correction still requires native compilation and adversarial/terminal tests before master trading is enabled.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) and [PR #19](https://github.com/Flux-web3/TickScalper/pull/19). No LIVE use, community distribution or profitability claim is approved.
