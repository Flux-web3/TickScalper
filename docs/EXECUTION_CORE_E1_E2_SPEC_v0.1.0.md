# E1/E2 — Shared MT5 Execution Adapter & Account Risk Governor
**Build specification v0.1.0 | evidence through 20 November 2026**
**Status: native MetaEditor compile probe PASS (20 Nov); owner-terminal runtime and broker execution validation remain NOT RUN**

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

1. Strategy emits a unique, versioned TradeIntent. It does not call broker APIs.
2. E2 validates the immutable account policy, account state, market data and existing exposure.
3. E2 calculates risk and margin, then persists a durable reservation before execution.
4. E1 revalidates the executable quote, quote age, spread, price deviation, symbol contract, stop distance and permitted execution/filling mode.
5. `OrderCheck()` must return true and its check-result retcode must be successful.
6. E1 durably records SUBMITTED before calling `OrderSend()`.
7. E1 calls `OrderSend()` once. API acceptance is not treated as a confirmed fill.
8. Definitive rejections may release only after confirming that no matching order or position exists. Timeout, connection, partial or contradictory outcomes become UNKNOWN and retain the reservation; never blindly retry.
9. Reconcile trade transactions, active positions/orders and position history. Confirm exact symbol, Magic Number, direction, volume, attached initial SL and stable position identifier.
10. E2 validates actual fill deviation, stop risk, current adverse floating loss, account/symbol/strategy exposure, margin, position count and daily-loss limits before the reservation becomes VISIBLE. A post-fill mismatch retains UNKNOWN, the position identifier and an account HALT for reconciliation.
11. A close is a separate risk-reducing operation. Only the durably owned position may be closed. E2 atomically admits VISIBLE → CLOSING under the account lock before E1 submits the one-shot close. A missing SL does not block an owned emergency close; an SL remains mandatory for new entries and post-fill acceptance.
12. An uncertain close remains CLOSING and is not blindly retried. Manual recovery may restore VISIBLE only after DEMO-mode confirmation that the same position identifier is still open and no matching pending order exists.
13. Release a reservation only after the broker is flat, no matching order remains, and matching entry/exit history and equal volumes are independently verified.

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
1. E0 harness compile and unarmed identity preflight, then negative preflight and supervised Tickmill DEMO order/close lifecycle acceptance.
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

## 10. Current implementation status — 20 November 2026

- Contracts, account ledger/lock, risk governor and execution adapter are implemented in the PR #13/#14 source stack. They are not yet integrated with STR-01/STR-02.
- Source-policy suite: **75/75 PASS** in [PR #15 CI run 44665949406](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406). These are Python checks over source policy, not native MT5 runtime tests.
- Native MetaEditor 5.0.0.6327 compile: the E1/E2 no-trade compile probe generated an EX5 with **0 errors / 0 warnings** in run 44665949406; it is included in [artifact 14597014438](https://github.com/Flux-web3/TickScalper/actions/runs/44665949406/artifacts/14597014438).
- Owner-terminal E1/E2 probe execution: **NOT RUN**. Ledger replay/corruption, restart/crash recovery, contention, risk-boundary, HALT/CLEAR and emergency-close runtime matrix: **NOT RUN**.
- E0 unarmed identity/attachment preflight: **PASS** for EURUSD and XAUUSD on Tickmill-Demo on 20 Nov; no orders/deals/positions. E0 negative matrix and paired BUY/SELL lifecycle: **NOT RUN**.
- STR-01 / STR-02 TradeIntent integration: **NOT STARTED**.
- LIVE execution, profitability and community distribution: **NOT APPROVED / NOT PROVEN**.
