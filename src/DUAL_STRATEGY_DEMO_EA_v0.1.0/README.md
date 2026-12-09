# TickScalper Dual Strategy DEMO EA v0.1.4

Private MT5 owner-test EA with two independently switchable strategies:

- **STR-01:** tick momentum.
- **STR-02:** session-conditioned momentum using completed M1 bars.

Each strategy has its own Magic Number, signal state, cooldown and pending-fill confirmation. Both use the shared E1/E2 account-risk governor, durable reservation ledger and order-execution adapter.

New order submissions are driven only by incoming chart-symbol ticks; OnTimer remains responsible for STR-02 closed-M1-bar signal refresh, pending fill confirmation, policy refresh and position management. The 3-second quote-age guard remains in place and now reports whether a quote is missing, invalid, ahead of broker time or too old.

## Owner settings and internal presets

The Inputs tab exposes the DEMO master switch, the two strategy switches, requested lot (0.01 default, no EA-specific 0.01 cap), per-trade risk and daily loss. Broker-cost review/reserve and one-time maintenance actions are separate. Margin, position count, combined-risk budgets, spread/deviation, quote age, timers and all strategy parameters are preset internally.

The exact lot requested is accepted or denied; it is never silently rounded down or resized. Broker minimum/maximum/step, saved-equity risk budgets, stop distance, costs and available margin remain authoritative. Manual/other-EA positions count toward account-wide total/per-symbol risk, margin use and the position count.

## Execution behaviour

- Request/Instant entries require FOK and enforce configured deviation before submission.
- Market entries prefer FOK and fall back to IOC only when the symbol advertises IOC. A partial IOC fill becomes UNKNOWN plus shared HALT and requires operator reconciliation.
- Post-fill confirmation is non-blocking. Each strategy keeps a separate pending record, checked on incoming ticks and the management timer. Timeout uses the internal 5-second preset.
- The position/strategy management timer is preset to 500 ms. Lower intervals improve responsiveness but use more CPU.
- Both broker-side SL and TP are verified against the approved request. If either does not match, the reservation becomes UNKNOWN and a persistent HALT is raised. Do not assume protection; inspect the actual position and manually close it if a protective level is missing or wrong.
- A fill outside actual deviation/risk allowance also becomes UNKNOWN/HALT. The EA does not blindly retry or automatically liquidate uncertain fills.
- Risk-reducing closes are not blocked by the entry spread ceiling; fresh quote, permissions and broker-supported FOK-preferred/IOC-fallback filling remain required. Partial IOC closes are never automatically retried.
- Daily loss is a broker-server-day entry gate. It does not close positions or create a persistent HALT.

## Orphaned submission recovery

A SUBMITTED/UNKNOWN reservation can survive a terminal restart before MT5 exposes a position ID. Detection automatically latches a shared account HALT, blocking both strategies on both charts. **Reconcile Unconfirmed Submissions** is a one-time owner action for this case. After its configurable grace period (60 seconds default), it checks live positions/orders and broker history. It binds any found position/deal ID and keeps the reservation active until fully reconciled. It releases only when no live exposure and no deal/fill evidence exists, or a historical rejected/cancelled/expired order has unchanged remaining volume, and the owner confirms history was reviewed. It never force-clears a live order or position. A persistent HALT must be cleared separately after all reservations are RELEASED and the account is flat.

## Account risk and ledger

All visible account positions contribute to total/per-symbol risk, margin and the position count. Active reservations also count until matched to a visible position. Pending orders and positions with missing or unmeasurable server-side stop exposure block new entries.

The append-only ledger no longer has a fixed record-count cutoff. It grows dynamically and fails closed if memory allocation or file integrity fails. Because the entire ledger is replayed during transactions, a very large history can increase RAM use and execution time; tested archival/compaction is still required for sustained high-volume production. FILE_COMMON locking coordinates processes on one host, not separate VPS/machines.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) for installation and owner recovery, and [the testing protocol](../../../docs/TESTING_PROTOCOL.md) for the DEMO sequence.

**Private DEMO testing only. LIVE use, community distribution and profitability claims are not approved.**
