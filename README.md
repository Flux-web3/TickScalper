# TickScalper

MT5 strategy research and controlled DEMO execution for EURUSD and XAUUSD.

## Current stage

PR #19 contains the private owner-test EA with independently switchable STR-01 and STR-02 strategies using a shared account-risk governor and execution adapter.

- [PR #19](https://github.com/Flux-web3/TickScalper/pull/19) remains open, draft and unmerged.
- Test only on one dedicated **Tickmill-Demo hedging account** in one MT5 terminal.
- Follow the [owner guide](src/DUAL_STRATEGY_DEMO_EA_v0.1.0/OWNER_TEST_GUIDE.md) and [current testing protocol](docs/TESTING_PROTOCOL.md).

## Editable trading controls

**0.01 lots is the default, not an EA maximum.** The exact requested lot is checked against the broker's minimum, maximum and volume step. The EA never silently resizes it. An order is denied when that exact size exceeds the selected per-trade, total, symbol or strategy risk budget, cost reserve, or available margin.

Risk percentages, daily loss, margin use, open-position count, total/symbol/strategy risk, spread, deviation, quote age, order lifetime, position-confirmation timeout, management timer and strategy parameters are editable. The saved equity reference anchors percentage-based cash limits.

Account exposure is measured account-wide. Manual and other-EA positions contribute to total/per-symbol risk, used margin and the position count. Any pending account order or unprotected/unmeasurable existing position blocks new entries until reconciled. STR-01 and STR-02 can hold separate positions on one symbol on a hedging account, but each strategy can have only one active reservation per symbol.

## Execution and recovery

- Request/Instant entries use FOK and enforce the configured deviation before submission.
- Market Execution prefers broker-supported FOK, then uses IOC when that is the only advertised fill mode. IOC partial entries/closes become UNKNOWN, latch the shared HALT and require operator reconciliation; there is no automatic retry or remainder order. Market deviation is checked after the broker-selected fill.
- Post-fill confirmation is non-blocking. Each strategy has its own pending-confirmation state; checks run on incoming ticks and the editable management timer. Default timeout is 3 seconds.
- Position/strategy management timer defaults to **500 ms** and is editable down to 100 ms. Faster intervals use more terminal CPU.
- The EA verifies the actual broker-attached SL and TP against the requested levels. If either is missing or wrong, the trade becomes UNKNOWN/HALT. Do not assume it is protected; inspect the live position and close it manually if protection is absent or incorrect.
- A Market fill outside the configured deviation or risk budget becomes UNKNOWN/HALT. The EA does **not** auto-close or normally manage an uncertain fill; manually reconcile/close it, or let verified broker-side protection close it.
- Entry spread does not block a risk-reducing close. Closes use broker-supported FOK-preferred/IOC-fallback filling; a partial IOC close locks the reservation and latches shared HALT.
- The daily-loss stop blocks new entries for the remainder of the broker-server day. It is separate from a persistent execution-integrity HALT and does not close existing positions.

A guarded **Reconcile Unconfirmed Submissions** input recovers SUBMITTED/UNKNOWN reservations with no position ID after a configurable grace period (60 seconds default). Detection of an orphaned submission automatically latches the shared account HALT, blocking both strategies on both charts. The recovery checks live positions/orders and broker deal/order history. It releases only a reviewed no-fill reservation; a found position/deal remains reserved until flat-history reconciliation is complete. Clearing the persistent HALT is separate and requires every reservation RELEASED and the account flat.

## Ledger and release boundary

The ledger no longer has a fixed 50,000-intent cutoff. It grows dynamically and fails closed on memory allocation, file-read, file-write or corruption errors. The append-only history is replayed during transactions, so very large files can increase RAM use and processing time; tested archival/compaction is still needed for sustained high-volume production. FILE_COMMON locking coordinates MT5 processes on one host, not separate computers/VPS hosts.

Orders require Allow DEMO Trading ON on both charts, **Allow Algo Trading** checked on both EA instances, MT5 global Algo Trading ON, reviewed broker costs, and all account/quote/stop/risk/margin checks passing.

A successful compile and source tests do not prove broker fills, close lifecycle, live slippage or profitability. **LIVE use, community distribution and profitability claims are not approved.**
