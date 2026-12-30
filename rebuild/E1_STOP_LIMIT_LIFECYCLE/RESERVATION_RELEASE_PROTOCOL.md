# E2 reservation release: durable, idempotent protocol

Status: **implemented, natively compiled, executed offline with fault injection (72/72).** It has not been exercised on a Tickmill DEMO account. No broker request was made in producing this evidence.

## 1. Root cause

The E2 risk ledger (`TickScalper\SharedRisk\<acct>.events`) and the E1 pending-order journal (`TickScalper\PendingOrders\<acct>.events`) are two append-only files, each with its own lock. Every release site did the following:

1. verify the terminal broker evidence;
2. append `RELEASE` or `RELEASE_PENDING` to the **ledger** (the commit point for risk);
3. append the terminal state to the **journal**.

A crash, a short write or a failed write between steps 2 and 3 left a **released ledger row behind a non-terminal journal record**. On the next pass, reconciliation called the release again. The governor correctly refuses to release a `RELEASED` row, so there was never a double release or an exposure undercount. However, the adapter treated that refusal as a release failure and latched HALT. The journal therefore never reached a terminal state, and every later pass repeated the refusal and the HALT. This was a permanent, unrecoverable fail-closed dead end. For a definitive `OrderSend` rejection the journal was left in `SENDING`. After a restart that became `UNKNOWN_HALTED` with no order found, and it stayed halted for good.

### 1a. A second, more severe pre-existing defect found by executing the code

`CSTR1AccountRiskGovernor::AppendEvent` wrote the event time as `(string)TimeTradeServer()`. MQL5 renders that as `2026.12.29 14:52:06`, but replay requires `StringFormat("%I64d",...)`, an integer epoch. As a result, **every ledger line the governor itself wrote was unreadable on the next load**. That includes `RESERVE`, `SUBMITTED`, `VISIBLE`, `RELEASE` and the rest. Captured bytes from the real code (offline run):

```
STR1RISK4|RESERVE|...|1798555826|0              <- fixture (integer)
STR1RISK4|RELEASE|...|2026.12.29 14:52:06|0     <- written by production AppendEvent
```

The defect dates from `07dd2b2` (2026-12-16). Python source-policy tests could not detect it because they never execute MQL5. The native fault-injection run detected it on its first execution.

- Effect: fail-closed. The next `Init` or transaction returns `LEDGER_CORRUPT_LINE_n_LEDGER_EVENT_TIMESTAMP_INVALID_OR_NONMONOTONIC` (or `..._RESERVATION_FIELDS_INVALID` for a `RESERVE`). No exposure is undercounted, but the governor cannot be used after its first write.
- Fix: write `StringFormat("%I64d",(long)TimeTradeServer())`. The halt-event writer already used the correct form.
- **Existing ledgers written by earlier builds are not repaired, edited or deleted.** Any account ledger that contains a governor-written line from the PR #22 line before `7fa8b99`, or from the #30→#34 chain up to `c1ad4f4`, remains unreadable (now reported as `LEGACY_TIMESTAMP:`), and the harness will refuse `INIT` for that account (fail closed). Recovering such an account is an operator decision; see `OWNER_MT5_REQUIRED_TESTS.md` OWNER-T12.

## 2. Corrected protocol

The implementation is `CSTR1PendingStopLimitAdapter::CommitReleaseThenJournal`. Prepared recovery uses `RecoverPreparedWithoutSend`, which never releases: it only completes the journal row of a release already committed in the ledger while no matching order or position is visible. Otherwise it keeps the reservation and raises HALT. The commit-state query is the governor method `ReleaseCommitState`.

| Step | Action | Durable effect | If interrupted or failed here |
|---|---|---|---|
| 1 | Verify the terminal broker evidence (caller) | none | Nothing was written. The next pass re-verifies. |
| 2 | **Release intent**: the durable pre-release journal record (`PREPARED`, `SENDING`, `WORKING`/`ACTIVATED`, `PROTECTED`/`FILLED_UNPROTECTED`) plus the re-verifiable broker evidence. `ReleaseCommitState` reads the ledger under its lock. | none (read-only) | Ledger unreadable, lock busy, row missing, or released by a different event/prior state/position id → `CONFLICT` → **HALT**. The record and reservation are kept. Nothing is released. |
| 3 | **Governor release** (`ReleasePreSend` / `ReleasePendingNoFill` / `ReleaseAfterFlatHistory`), skipped if step 2 returned `COMMITTED` | **commit point**: one ledger append | Failure, or a write of unknown outcome, → re-read the commit state. Unless it is exactly `COMMITTED` → **HALT** `RESERVATION_RELEASE_NOT_COMMITTED`. The reservation is kept and the journal is not touched. A short ledger write leaves a torn line, so the next load fails closed. |
| 4 | **Release completion**: append the terminal journal state | journal append | Failure or short write → **HALT** `RELEASE_COMMITTED_JOURNAL_COMPLETION_PENDING`. The journal record stays non-terminal. |
| 5 | **Recovery** on any later pass | — | Step 2 returns `COMMITTED` for exactly this kind, so step 3 is skipped and only step 4 is redone. If the journal is already terminal, nothing is written (`ALREADY_COMPLETE_NO_ACTION`). |

There is no separate "prepare" record. The durable journal record that precedes every release, together with the immutable terminal broker evidence, serves as the release intent, and the single ledger append is the atomic commit. This is equivalent to prepare/commit because a crash before the commit leaves the risk held, and a crash after it is completed idempotently, never repeated. Adding a third file write would add a further failure point without adding information. If the owner wants a separate prepare record for auditability, it can be added.

### What a committed release is matched against

`ReleaseCommitState` derives in memory only, during ledger replay, which event released the row (`release_event`) and from which state (`release_prior_state`). The on-disk ledger format is unchanged.

| Kind | Must be | Prior state | Position id |
|---|---|---|---|
| `PRE_SEND` | `RELEASE` | `RESERVED` | 0 |
| `DEFINITIVE_REJECT` | `RELEASE` | `SUBMITTED` | 0 |
| `PENDING_NO_FILL` | `RELEASE_PENDING` | `SUBMITTED` or `UNKNOWN` | 0 |
| `FLAT_POSITION` | `RELEASE` | `VISIBLE`, `CLOSING` or `UNKNOWN` | equal to the journal's id |

`DEFINITIVE_REJECT` also covers a request that the submission gate refused, so nothing was sent. Only the program instance that was refused can make that release.

A definitive rejection is **never released during recovery**. Only a release already committed at send time is completed. That completion also requires that no order or position with this symbol and magic exists, checked before the generic `SENDING → UNKNOWN_HALTED` path.

### Guarantees

- **Never released twice**: the governor refuses `RELEASED → RELEASED`, and the protocol skips the release whenever it is already committed.
- **A failed journal write is not a committed transition**: the journal record stays non-terminal and the state is latched in HALT.
- **No assumption that a write in memory is durable**: every short write is detected (`written < expected` for both journal and ledger appends, and now for halt events too), and a failed release is re-read from disk rather than assumed.
- **No exposure undercount**: risk is freed only by a committed ledger event.
- **No automatic HALT clear, no policy rebind, no broker request**: these are pinned by `tests/test_release_protocol_source_policy.py`. HALT stays latched after recovery completes, and the operator clears it, in the order given in `PERSISTENCE_INTEGRITY.md` section 6.
- `FileFlush` returns no status in MQL5, so durability beyond the OS buffer cannot be observed and is not assumed.

## 3. Fault-injection results (native, real code, offline)

`MQL5/Scripts/STR1_ReleaseProtocol_FaultInjectionTests.mq5` defines `STR1_FAULT_INJECTION` and drives the real governor, journal and adapter protocol against files under `Common\Files\TickScalper\FaultTest\`. No production program defines the seam, and a source-policy test enforces this. The script calls no submit, cancel, reconcile or trade function. It ran in a portable MT5 terminal (build 6410, Wine) with no account logged in: `account_login_present=false orders_total=0 positions_total=0`.

Case numbers below are the script's own. Other documents write them as `FI-T01` to `FI-T13`, to separate them from the owner tests `OWNER-T1` to `OWNER-T14`.

| # | Scenario | Durable result asserted | Result |
|---|---|---|---|
| T01 | Prepared recovery | No `RELEASE`, reservation `RESERVED`, journal `PREPARED`, HALT stored | PASS |
| T02 | Restart after governor release, before journal completion | Pass 1: committed, completion pending, journal `PREPARED`, HALT. Restart: journal completed, still one `RELEASE`, HALT kept. Duplicate request: no-op. | PASS |
| T03 | Journal short write at completion | Short write reported. Torn journal refuses to load. One `RELEASE`. HALT. Recovery refuses. | PASS |
| T04 | Ledger append failure | Reservation `RESERVED`, no `RELEASE`, journal `PREPARED`, HALT. Repeating the in-process release step directly releases once. Restart recovery does not do this: it keeps the reservation and HALT (T01). | PASS |
| T05 | Ledger short write | Not treated as committed. Torn ledger refuses to load. Kill file present. Journal not completed. | PASS |
| T06 | Duplicate release requests (×4 plus a direct governor call) | Exactly one `RELEASE`. The governor refuses the re-release. No HALT from duplicates. | PASS |
| T07 | Corrupt release record appearing mid-session | Conflict, no release, journal `PREPARED`, kill file present, restart refuses `Init` | PASS |
| T08 | Conflicting release records (pending vs pre-send; mismatched position id) | Conflict → HALT. Journal not completed. | PASS |
| T09 | Lock acquisition failure (ledger, journal) | No release. Reservation kept. Released once after the lock recovers. | PASS |
| T10 | Real lock contention (file held open) | Bounded wait of 83 ms. Read and release both refused (error 5004). Reservation intact after the holder exits. Lock file not deleted. | PASS |
| T11a–c | Redo for each kind (no-fill, flat, definitive rejection) | Completed without re-release | PASS |
| T11d | Uncommitted definitive rejection during recovery | Never released. Reservation `UNKNOWN`. Journal `SENDING`. HALT. | PASS |
| T12 | Three consecutive failed completions, then success | One `RELEASE` throughout. Completed on the 4th pass. | PASS |
| T13 | Instance-lock semantics | Second open refused (5004). Another account key isolated. Re-acquired without deletion. | PASS |

Total: **72 assertions, 72 passed**. Mutation check: when the committed-release check was disabled in a build copy, the same run produced 8 failures (T02, T06, T11a–c, T12), so the tests detect that regression.

**Limits, stated plainly:**

- These are simulated faults in a real MT5 runtime. They are **not** Tickmill broker evidence.
- In this script a process kill is modelled by injected failures at each write boundary, not by killing the terminal. Separately, a local run on commit `0389b5e` killed the terminal 12 times on the pre-send release path and recovered 1,000 of 1,000 reservations. That run is not in CI, does not cover other paths, and says nothing about power loss.
- `ReleasePendingNoFill` and `ReleaseAfterFlatHistory` verify broker history, which does not exist offline. Their redo paths were tested from a committed state. A first-time release through them needs a DEMO account; see `OWNER_MT5_REQUIRED_TESTS.md`.

## 4. Broker order ownership (comment reliance)

| Question | Finding (from source; broker behaviour to be confirmed in OWNER-T7 and OWNER-T14) |
|---|---|
| Which identifiers correlate the objects? | Order ticket (`ORDER_TICKET` = `DEAL_ORDER` = history order ticket) → `DEAL_POSITION_ID` → `POSITION_IDENTIFIER`. Symbol and magic are checked at every hop, along with type, volume and prices (`ActiveOrderMatches` / `HistoryOrderMatches`). |
| Is the ticket stable through activation? | MT5 keeps the same order ticket when a Stop-Limit becomes a Limit. The adapter requires this (`PENDING_ACTIVE_ORDER_TICKET_CHANGED_OR_COLLIDED_WITH_DURABLE_INTENT`). It has not yet been observed on Tickmill (OWNER-T7). |
| When is the comment used? | **Only** for ticket-less recovery, after `SENDING` with no acknowledgement recorded. Once a ticket is durable, the comment is ignored. |
| Comment altered, truncated or absent | Active book: a same symbol/magic order with a different comment → `PENDING_ACTIVE_ORDER_COLLISION_DURING_TICKET_RECOVERY`. History: **previously skipped silently**, which still ended in HALT through `PENDING_ORDER_TICKET_NOT_RECOVERABLE`. **Now** a same symbol/magic history order set up at or after the intent's creation with a different comment → `PENDING_HISTORY_ORDER_COMMENT_MISMATCH_OWNERSHIP_AMBIGUOUS`. In every case: HALT, reservation kept, no release. |
| Truncation | The comment is `S1_` plus the first 24 characters of the intent id (27 characters, within MT5's 31). Two intent ids that share a 24-character prefix produce the same comment and fail closed as `MULTIPLE_*_MATCH`. |
| Is there an unambiguous fallback? | No. Without a ticket or a preserved comment, symbol + magic + type + volume + prices + time window can narrow the candidates but cannot prove ownership. The adapter therefore does not use them for ownership. **Ownership inconclusive ⇒ HALT and the reservation is kept.** Identity matching is not weakened. |

## 5. Locks and single instance

- Locks are exclusive `FileOpen` handles without `FILE_SHARE_*`. They are held by the OS, so a crashed process releases its handle and no stale lock can survive the process. Lock files are never deleted for recovery (T10, T13; pinned).
- Acquisition is bounded to 5 × 20 ms. 83 ms was measured under contention. On failure the call fails closed, and it is never a broker retry.
- Account isolation: lock, ledger, journal and instance files are keyed by a hash of company, server, login and currency.
- Two simultaneous initialisations of the harness (T2 in the owner matrix), process interruption while holding a lock, and cross-terminal contention need a real terminal pair and remain owner tests.

## 6. Release after an owner reconciliation

For a close by hand or a late fill (`OPERATING_SAFETY.md` section 7). Same commit point, one step before it:

| Step | Durable effect | If it stops here |
|---|---|---|
| 1. Evidence complete and equal to what the owner confirmed, read under the account lock | Refusal: `REVIEW … REFUSED` in the chart register | Nothing released |
| 2. `REVIEW … ACCEPTED` with all deals, hash, reason and time in the chart register, read back | Decision | Reservation held. An `ACCEPTED` without a `RELEASE` in the ledger released nothing. Nothing continues by itself; the owner repeats the action |
| 3. `RELEASE` appended to the ledger, same line format | **Commit point** | As in section 2: HALT, and the journal is completed in the next pass |
| 4. Journal `CLOSED_CONFIRMED` through `CommitReleaseThenJournal` | Completion | |

The ledger line does not say that the owner decided it. The chart register does. The code path that releases by itself (`VerifyFlatHistory`) does not accept these exits. Tests L29 and L30.

## 7. Related rules

Ledger and journal are now also compared as a pair before and after every reconciliation, and damaged, missing or unproven empty files refuse to load. See `PERSISTENCE_INTEGRITY.md`.
