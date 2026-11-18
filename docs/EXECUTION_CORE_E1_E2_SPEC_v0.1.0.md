# E1/E2 — Shared MT5 Execution Adapter & Account Risk Governor
**Build specification v0.1.0 | 18 November 2026**
**Status: development source draft; not compiled or runtime-validated**

## 1. Objective

Build one broker-execution and account-level risk foundation that can be reused by STR-01, STR-02 and later strategy modules.

The strategy layer must answer: "Is there a valid opportunity, and what trade intent is proposed?"

The risk layer must answer: "May this account accept the incremental exposure, and at what volume?"

The execution adapter must answer: "Can the exact request be validated, submitted once, reconciled to broker state, protected, closed and proven flat?"

A strategy is never allowed to call OrderSend, CTrade, PositionClose or broker-specific order APIs directly.

## 2. Scope and non-goals

### In scope

- Versioned TradeIntent, RiskPolicy, RiskDecision, ExecutionReport and Reservation state definitions.
- Account-scoped durable risk reservations.
- Exact account identity pinning.
- Total-account, per-symbol and per-strategy risk budgets.
- Account margin ceiling, maximum position count and broker-day loss gate.
- Persistent master kill switch.
- One-shot FOK market entry with attached initial SL; v0.1 entry only on price-bounded Request/Instant execution modes.
- OrderCheck, OrderSend and subsequent broker-state reconciliation.
- One-shot owned-position close and flat-history release.

### Not in v0.1

- Signal generation or strategy-specific indicator logic.
- Pending orders, IOC, RETURN, asynchronous order submission or partial-fill management.
- Multiple concurrent strategies holding positions in the same symbol.
- Netting multiple strategy intents into a single MT5 net position.
- Correlation/FX-factor concentration or stress model.
- Persistent intraday equity high-water drawdown model.
- Automated liquidation when the kill switch is set.
- Cross-host/distributed reservation service.

## 3. Contracts

The versioned MQL5 structures are in MQL5/Include/STR1/Execution/STR1_ExecutionContracts.mqh.

### TradeIntent

The strategy supplies intent ID, strategy ID/version, exact symbol, side, unique Magic Number, requested volume, executable reference Bid/Ask, quote timestamp, stop/optional target, risk ceiling and expiry. A canonical 64-bit intent fingerprint binds every field, including side, SL/TP, quote, volume ceiling and expiry, to the durable reservation and subsequent broker reconciliation.

Intent IDs must be globally unique for the account. An intent ID is never reused, including after a rejected or completed request.

### RiskPolicy

The EA/operator supplies one account-wide policy, persisted in FILE_COMMON and shared across chart instances. Every new-entry adapter call must match its binding. The policy includes:
- exact expected company, server, login, currency and account mode; DEMO mode only in v0.1;
- hard v0.1 limits: EURUSD/XAUUSD symbol families only (suffixes accepted), maximum 0.01 lot per order, at most two open positions, and maximum 4% of account equity in used/reserved margin;
- master-enable flag;
- per-trade, total-account, per-symbol and per-strategy risk ceilings;
- margin-use ceiling as a percentage of current equity;
- maximum broker-day account loss;
- maximum open-position count;
- commission, swap/financing, slippage and other-fee reserves per lot;
- maximum entry deviation.

No numeric production policy is embedded as a recommended default. Missing/non-finite/zero limits fail closed. The policy must be separately reviewed and versioned before arming.

### RiskDecision

The governor returns ALLOW/DENY, reason, approved volume, calculated stop-loss plus cost reserve, required margin and pre-trade account/symbol exposure snapshots.

A stale, incomplete, expired or duplicate intent is denied.

### ExecutionReport

The adapter preserves OrderCheck/OrderSend retcodes and comments, request timings, order/deal tickets, filled volume/price and stable position identifier. A successful API call is not interpreted as a confirmed fill.

## 4. Account risk ledger and locking

### Account identity

The account ledger, lock, policy-binding and redundant halt-marker names are derived from a 64-bit non-cryptographic FNV-style hash of:
ACCOUNT_COMPANY | ACCOUNT_SERVER | ACCOUNT_LOGIN | ACCOUNT_CURRENCY.

Credentials/passwords are not stored. The exact account identity is checked against policy before an intent is considered.

### Locking

The account lock and append-only event ledger are in MT5 FILE_COMMON. The lock file is opened with FILE_READ|FILE_WRITE and no FILE_SHARE_READ/FILE_SHARE_WRITE flags. Per the MQL5 file API, exclusive access is granted when no share flags are specified and the file is already open.

This coordinates EAs/terminals that share the same local Common Files directory. It is **not distributed locking across separate computers or VPS hosts**. All MT5 processes trading the same account must be on one host until a central coordinator is implemented.

Reference: https://www.mql5.com/en/docs/files/fileopen

### Ledger

The ledger is append-only. Events:
- RESERVE
- SUBMITTED
- UNKNOWN
- VISIBLE
- RELEASE

A reservation is flushed before the order request is sent. If the EA terminates between the durable reservation and OrderSend, the reservation remains and blocks replacement exposure until reconciled. A partial/unknown response is not retried blindly.

The first implementation stores a maximum of 50,000 unique intent records. It fails closed at capacity. Before production, implement tested snapshot/rotation/archival with integrity checks and preserved audit records.

## 5. Risk calculation

### Proposed order

For the current executable-side entry price and protective stop, the governor uses OrderCalcProfit() to estimate adverse stop outcome in account currency, then adds configured per-lot commission, swap/financing, slippage and other-fee reserves.

OrderCalcMargin() estimates the incremental margin requirement. Volume is rounded down to SYMBOL_VOLUME_STEP. If broker minimum volume does not fit remaining risk/margin, the intent is rejected.

### Existing exposure

Every open position is inspected:
- symbol, Magic Number, volume, side, open price and SL;
- stop-loss exposure from OrderCalcProfit();
- configured cost reserve.

An open position without a server-side SL, with stale/unavailable quotes, or whose stop risk cannot be computed blocks new entries. A stop that locks profit is a zero stop-loss exposure rather than a failed loss calculation; current adverse floating loss is still included if larger than the entry-to-stop calculation.

Any account pending order blocks new entries in v0.1. This is intentionally conservative: pending-order risk/remainder semantics are not implemented yet.

The risk total is:
- all active reservations, matched against visible positions using symbol/Magic Number;
- plus any actual position risk exceeding its corresponding reservation;
- plus unreserved external position risk.

Used margin is actual ACCOUNT_MARGIN plus margin held for active reservations not yet represented by a visible position.

### Single position per symbol

The governor blocks a new intent if:
- any active reservation exists for the same symbol; or
- any position already exists for that symbol.

This is intentional for v0.1. It avoids multiple strategy writers and netting-account Magic Number ambiguity. It means STR-01 and STR-02 cannot simultaneously hold separate positions in the same symbol under this first version.

### Strategy cap

Active reservations are attributable to their strategy IDs. Existing external/manual positions still count toward total and symbol risk; they cannot safely be attributed to a strategy without a matching reservation.

## 6. Daily loss and kill switch

Daily net P&L is approximated as:
- broker-day deal profit, commission, swap and fees from history; plus
- current account floating P&L.

A threshold breach creates redundant .kill/.halt marker files and appends an account-wide HALT control record to the event ledger; all new reservations are denied across same-host terminals. This is conservative for positions carried over from prior days because their current floating P&L is included in today's check.

The post-fill validator also checks actual fill price against the intent deviation limit and the actual position against trade/account/symbol/strategy risk, margin, max positions and daily loss. Any mismatch/overrun preserves UNKNOWN plus the position identifier, appends a HALT event and requires reconciliation. This is not yet a peak-to-trough intraday equity drawdown model. A persistent equity high-water mark and recovery rules require a separate tested implementation.

The kill switch does not automatically close positions. Clearing requires:
- operator confirmation string CLEAR_STR1_ACCOUNT_KILL_SWITCH;
- no active reservations in the ledger;
- no open positions or pending orders;
- append a durable STR1HALT1|CLEAR ledger event after removing the redundant .kill/.halt markers;
- subsequent re-evaluation of current account exposure before any new intent is admitted.

## 7. Execution lifecycle

1. Strategy emits a unique TradeIntent.
2. Risk governor validates policy/account/market data, measures account exposure, sizes volume and writes RESERVE.
3. Adapter rechecks current quote/spread/age/deviation, Request/Instant price-bounded execution mode, symbol contract, stop and FOK support. Market/Exchange entry execution modes are refused in v0.1; the close path remains risk-reducing and is separate.
4. OrderCheck() must return true and check.retcode == 0.
5. Adapter writes SUBMITTED durably.
6. Adapter calls OrderSend() exactly once.
7. Definitive rejection can release only after confirming no matching position/order.
8. Timeout/connection/error/partial/contradictory outcomes become UNKNOWN; the reservation stays active. No blind retry.
9. Caller confirms the exact symbol/Magic/direction/volume/initial-SL/stable position identifier; the governor validates actual broker fill price, stop risk, current adverse floating loss, account/symbol/strategy risk, margin, max positions and daily loss before marking VISIBLE. A failure retains UNKNOWN plus the observed position identifier and persists an account HALT.
10. Close is one-shot, owned-position-only and FOK. An SL is not required to send a close: an owned position without a server-side SL must remain closable for emergency risk reduction. Entry and post-fill acceptance still require an SL. Before OrderCheck/OrderSend, the governor atomically changes VISIBLE → CLOSING under the account lock. A competing chart cannot submit a second close for the same reservation.
11. An uncertain close leaves the durable reservation in CLOSING and is never blindly retried. A definitive pre-send or server rejection can restore VISIBLE only after the original owned position/identifier is re-confirmed.
12. For an ambiguous close, an operator may call `RestoreVisibleAfterManualCloseReconciliation` with the exact confirmation `CONFIRM_CLOSE_REMAINS_OPEN`. The function requires DEMO mode, CLOSING/UNKNOWN state, a still-open position matching symbol/Magic Number/stable position ID, and no matching pending order. It only transitions the reservation back to VISIBLE; a subsequent close request remains a separate explicit operation.
12. Release is permitted only after broker flat state and matching position history are independently verified.
11. Reservation release requires no position on the symbol, no matching order, and position history with valid matching entry/exit deals and equal volumes.

OrderSend and its retcode are not proof of final position state. Reconcile OnTradeTransaction, active positions/orders and history.

References:
- https://www.mql5.com/en/docs/trading/ordercheck
- https://www.mql5.com/en/docs/trading/ordersend
- https://www.mql5.com/en/docs/series/historyselectbyposition
- https://www.mql5.com/en/docs/trading/ordercalcprofit
- https://www.mql5.com/en/docs/trading/ordercalcmargin

## 8. Integration contract for STR-01 and STR-02

Both strategies must:
- build a TradeIntent only;
- provide exact account/symbol profile, source quote time, executable Bid/Ask, volume ceiling and protective stop;
- use independent strategy IDs, versions, parameters and evidence;
- accept DENY without retrying outside the governor;
- never modify or bypass the master kill switch or account policy.

The shared governor/adapter owns broker execution and lifecycle. Strategy-specific exits will be expressed as close intents/actions through the adapter, not broker calls from strategy code.

Integration order:
1. E0 harness compile and Tickmill DEMO lifecycle acceptance.
2. E1/E2 MetaEditor compile and native deterministic tests.
3. Multi-chart and restart/crash contention tests on one host.
4. Integrate STR-01 as a TradeIntent producer.
5. Integrate STR-02 independently using the same interface.
6. Add same-symbol multi-strategy/netting and correlation concentration only after v0.1's exclusive-symbol policy is proven.

## 9. Required test matrix

| Area | Required scenarios |
| --- | --- |
| Account identity | exact match; wrong company/server/login/currency/mode |
| Reservations | duplicate intent; duplicate symbol; duplicate Magic+symbol; 2 chart instances race |
| Persistence | restart with RESERVED, SUBMITTED, UNKNOWN and VISIBLE records |
| Concurrency | two charts same symbol; EURUSD and XAUUSD at once; two MT5 terminals on same Common Files host |
| Risk | min volume cannot fit; per-trade cap; account cap; symbol cap; strategy cap |
| Margin | insufficient free/equity margin; two instruments reserve margin concurrently |
| Existing exposure | protected/unprotected position; uncomputable stop; existing pending order |
| Daily loss | below threshold; exact threshold; threshold breach writes persistent kill file |
| Kill switch | active blocks entries; cannot clear with reservations; operator clear after reconciliation |
| Execution | failed OrderCheck; successful OrderCheck; definitive reject; DONE; PLACED; PARTIAL; timeout; disconnect; unknown |
| Reconciliation | position visible; magic/symbol/direction mismatch; changed/missing SL; partial volume |
| Close | owned position with/without SL; unowned position; FOK unavailable; close reject; ambiguous close and manual reconciliation |
| Flat release | missing history; entry without exit; volume mismatch; reversal; unexpected exit reason; valid fully flat history |

No scenario is accepted based on Python source-policy tests alone. Native MQL5 compile, deterministic MT5 tests and supervised Tickmill DEMO evidence are mandatory.

## 10. Current implementation status

- Contracts: implemented in source, not compiled.
- Account ledger/lock: implemented in source with 64-bit account partition/policy fingerprints; not contention-tested.
- Risk governor: first fail-closed implementation; DEMO-only symbol/volume/position/margin limits and current floating-loss checks apply.
- Execution adapter: one-shot FOK price-bounded entry and exclusive CLOSING-state close implementation; owned positions may be closed without an SL; ambiguous-close retry is gated by explicit manual reconciliation. Not broker-tested.
- Python source-policy suite: **68/68 passed** in [PR #13 workflow run 44338170106](https://github.com/Flux-web3/TickScalper/actions/runs/44338170106) on source commit `cf192c6fbb4cdf378c32a4c7158a9bd6d2c6d56b`; Python `compileall` passed. Three later commits changed documentation only; source and tests are unchanged from the tested commit. This is not MQL5 compilation or MT5 runtime validation. The old 43/43 result is historical only.
- MetaEditor compile: NOT RUN.
- Native MT5 tests: NOT RUN.
- E0 DEMO acceptance: NOT RUN.
- STR-01 / STR-02 integration: NOT STARTED.
- EX5 / compiled ZIP: NOT AVAILABLE.
- LIVE execution/community release: NOT APPROVED.
