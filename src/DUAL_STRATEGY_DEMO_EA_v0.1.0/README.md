# TickScalper Dual Strategy DEMO EA v0.1.1

Private MT5 owner-test EA with two independently switchable strategies:

- **STR-01:** tick momentum.
- **STR-02:** session-conditioned momentum using completed M1 bars.

Each strategy has its own Magic Number, signal state and cooldown. Both use the shared E1/E2 account-risk governor, durable reservation ledger and execution adapter.

## Editable owner settings

The Inputs tab exposes requested lot size (0.01 default, no EA-specific 0.01 cap), per-trade risk, daily loss, margin use, account position count, combined total/per-symbol/per-strategy risk, cost reserve, spread, deviation, quote age, order lifetime, position-confirmation timeout and strategy parameters.

The exact lot requested is accepted or denied; it is never silently rounded down or resized. Broker minimum/maximum/step, saved-equity risk budgets, stop distance, costs and available margin remain authoritative. Manual/other-EA positions count toward account-wide total/per-symbol risk, margin use and the position count.

Default values are editable starting settings, not fixed code ceilings. Mathematical validation remains: positive amounts, valid ratios/session hours, minimum lookbacks and enough tick-buffer capacity for the selected lookback.

## Execution behaviour

- Request/Instant entries require FOK and enforce the configured deviation before submission.
- Market entries are accepted only when the symbol advertises FOK support. Market requests leave price/deviation unset because the broker selects the fill price. The EA still checks quote age, spread and movement from the original intent before sending, then compares the actual fill price and stop risk after the position appears.
- A Market fill outside the configured deviation or risk budget is marked UNKNOWN and latches a persistent HALT. The EA does **not** automatically liquidate that uncertain position; its server-side SL/TP remains attached. The owner must manually close or otherwise reconcile it, keep the EA attached for flat-history verification, then clear HALT only when all reservations are released.
- Exchange, unknown and Market-without-FOK modes are not supported. Read BROKER SYMBOL PREFLIGHT on each chart; both must report entry_compatible=YES.
- After a successful broker response, position visibility is checked for the editable timeout (3 seconds by default). An unconfirmed fill becomes UNKNOWN/HALT; it is never blindly retried.
- The entry spread ceiling does not block risk-reducing closes. A close still needs fresh market data, valid permissions and FOK.
- The daily-loss stop blocks new entries for the rest of the Tickmill server day. It is rechecked immediately before submission, does not create a persistent HALT, and does not automatically close existing positions.

## Account risk and ledger

All visible account positions contribute to total/per-symbol risk, margin and the position count. Active reservations also count until matched to a visible position. Pending orders and positions with missing or unmeasurable server-side stop exposure block new entries.

The append-only ledger has a 50,000 unique-intent technical capacity and fails closed at capacity. Its exclusive FILE_COMMON lock coordinates MT5 processes on one host, not separate VPS/machines. Archive/compaction and multi-host coordination are still required before sustained high-volume production.

See [OWNER_TEST_GUIDE.md](OWNER_TEST_GUIDE.md) for installation and input steps and [the testing protocol](../../../docs/TESTING_PROTOCOL.md) for the DEMO sequence.

**Private DEMO testing only. LIVE use, community distribution and profitability claims are not approved.**
