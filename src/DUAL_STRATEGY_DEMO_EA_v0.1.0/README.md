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
- STR-02 build [47883556510](https://github.com/Flux-web3/TickScalper/actions/runs/47883556510) passed before the E2 daily-loss changes. The first daily-loss build [47884240311](https://github.com/Flux-web3/TickScalper/actions/runs/47884240311) failed because the tax deal enum was incorrectly named; source now uses documented `DEAL_TAX`. A fresh full build is required.
- MetaEditor/terminal 5.0.0.6380; 7/7 targets compiled with 0 errors / 0 warnings; 58/58 manifest entries independently verified.
- The earlier dual EA SHA-256 `E5D29A813FD97531AB82985F12483F4C85A5F457563E4B1BC3BD1F2C6754B760` does not include the daily-loss correction and is not the current binary.

## Outstanding risk-control caveat

The E2 daily-loss source correction excludes external cash movements, fails closed on corrections/cancelled trades, and adds only negative floating PnL so open gains cannot offset realised losses. Older floating losses are included conservatively. The tax deal enum spelling was corrected after the first compiler attempt; a fresh native build and adversarial/terminal tests remain required. The daily-loss currency threshold is fixed from equity at first policy binding and does not automatically recalculate each broker day.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) and [PR #19](https://github.com/Flux-web3/TickScalper/pull/19). No LIVE use, community distribution or profitability claim is approved.
