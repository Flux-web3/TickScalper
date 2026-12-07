# TickScalper Dual Strategy DEMO EA v0.1.0

This is the first combined trading test build for STR-01 and STR-02.

- STR-01: tick-momentum entry using the existing TickMomentum feature engine.
- STR-02: session-conditioned M1 intraday momentum.
- Each strategy has a separate Magic Number, entry cooldown, signal state and exit ownership.
- Both use the shared E1/E2 account risk governor and execution adapter.
- The EA requires Tickmill-Demo and a hedging account. It supports EURUSD and XAUUSD chart symbols (including broker suffixes).
- The login allowlist and signed local licence are bypassed only in this private owner-test binary. The bypass is compile-time scoped to this EA.

Research parameters and ATR exits are provisional test settings. A compiled EA is not evidence of a profitable strategy. Do not use a LIVE account or distribute this build to community testers.
