# Persistence integrity: defects D9–D19

Status: **implemented, natively compiled, tested offline.** Nothing here has been observed on a Tickmill account, and no broker request was made. This is not evidence that the system is ready for live or DEMO order placement.

File formats are unchanged. Ledger, journal, HALT and policy files written by a valid earlier build still load. Two new files exist per account, both written only by the owner's setup script.

## 1. Files

`<acct>` is a hash of company, server, login and currency. All paths are under `Common\Files\TickScalper\`.

| File | Content | Created by |
|---|---|---|
| `SharedRisk\<acct>.events` | Risk ledger, `STR1RISK4` and `STR1HALT1` records | Setup script (empty) |
| `PendingOrders\<acct>.events` | Order journal, `STR1PEND2` records | Setup script (empty) |
| `SharedRisk\<acct>.policy` | `STR1POLICY1\|fingerprint\|policy id` | Setup script |
| `PolicySetup\<acct>.intent` | Setup started (`STR1SETUP1`, stage `INTENT`) | Setup script |
| `PolicySetup\<acct>.audit` | Setup finished (`STR1SETUP1`, stage `COMMITTED`) | Setup script |
| `SharedRisk\<acct>.kill`, `.halt` | HALT markers | Governor |
| `*.lock`, `DemoHarness\<acct>.instance` | Exclusive locks, held by the open handle | Setup script, harness |

The harness, governor and journal never create a ledger, a journal or a first policy binding.

## 2. Rules that must always hold

1. Every byte of a history file is accounted for: printable ASCII records, each ended by CR LF. Anything else refuses to load.
2. A missing or empty file is never read as "no exposure" without valid setup evidence.
3. Reconciliation reports success only if ledger and journal agree at the end of it.
4. No reservation is released because a file is missing, damaged or contradictory.
5. HALT raised by an instance stays on in that instance until an operator clear completes.
6. HALT is cleared only by the operator call, and only after the clear is on disk and read back.
7. Only the setup script makes a first policy binding, from values the owner typed.
8. A new event is never written with a time earlier than history already on disk.
9. Damaged files are never repaired, truncated, replaced or deleted by the program.

## 3. What changed, by defect

| ID | Problem | Behaviour now |
|---|---|---|
| D9 | A final record with no line ending loaded as valid | `INCOMPLETE_TAIL` |
| D10 | A shortened number at the end of a record could pass | The record must be terminated, and each number must equal its own canonical form. Position ids above the signed 64-bit maximum are refused |
| D11 | NUL bytes could end a read early and hide records | `NON_TEXT_CONTENT` with the byte offset |
| D12 | Missing and empty files counted as a clean account and were recreated | `MISSING` or `EMPTY_UNPROVEN`. Nothing is created. Empty is accepted only with a valid audit record, no HALT marker, and no broker activity since setup |
| D13 | Reconciliation succeeded while the two files disagreed | Pair check (section 5) at start, before submit and cancel, and at both ends of reconciliation |
| D14 | A clock step backwards could write a record that later made the ledger unreadable | The write is refused before it reaches the file. A HALT still latches through its marker files. New exposure waits until the clock passes the newest record |
| D15 | One error code covered old-format, cut-off and damaged files | Each refusal starts with a class (section 4) |
| D16 | A ledger read could reset a HALT whose disk write had failed | Separate session latch that no file read resets |
| D17 | Markers were deleted before the clear was recorded | Record, read back, then delete (section 6) |
| D18 | A reservation without a journal record was not reported | Reported by intent id on every start and reconciliation. New submissions blocked. The reservation is kept |
| D19 | The governor created the first policy binding itself | `ACCOUNT_RISK_POLICY_BINDING_MISSING`. No creation path remains in the governor |

## 4. Error classes and what the operator does

| Reason starts with | Meaning | Operator action |
|---|---|---|
| `MISSING:` | File not there | If the account was never set up, run the setup script. Otherwise treat it as lost history and stop |
| `EMPTY_UNPROVEN:` | File empty without proof | Stop. Treat as lost history |
| `INCOMPLETE_TAIL:` | Last record cut off | Stop. Copy and hash the files, then decide |
| `NON_TEXT_CONTENT:` | NUL or other non-text byte | Same |
| `LEGACY_TIMESTAMP:` | Written by a build with the old date format | Leave the file alone. See owner test OWNER-T12 |
| `UNSUPPORTED_SCHEMA:` | Written by another version | Find out which program wrote it |
| `CORRUPT:` | Any other invalid content | Stop. Copy and hash the files, then decide |
| `SETUP_...` | Setup evidence absent, interrupted, damaged or different from the policy | Reading, reconciling and cancelling still work where history is readable. New exposure is blocked |

Never edit, delete or recreate these files to get past an error.

## 5. Ledger and journal pairs

The check reads the ledger, the journal, then the ledger again. If the ledger changed in between, it repeats once, then reports `UNREADABLE`.

| Ledger | Journal | Result |
|---|---|---|
| `RESERVED` | `PREPARED` | RECOVERABLE, outcome uncertain: HALT, nothing released |
| `RESERVED` | none | RECOVERABLE, orphan: owner decision (D18) |
| `RESERVED` | anything later | INCONSISTENT |
| `SUBMITTED`, `UNKNOWN` | `PREPARED` | RECOVERABLE, outcome uncertain: HALT, nothing released |
| `SUBMITTED`, `UNKNOWN` | `SENDING` to `FILLED_UNPROTECTED`, `UNKNOWN_HALTED` | CONSISTENT |
| `SUBMITTED` | `PROTECTED` | INCONSISTENT |
| `UNKNOWN` | `PROTECTED`, same position id | CONSISTENT |
| `VISIBLE` | `PARTIAL_FILL`, `FILLED_UNPROTECTED`, `PROTECTED`, `UNKNOWN_HALTED`, same position id | CONSISTENT |
| `VISIBLE` | anything earlier | INCONSISTENT |
| `CLOSING` | any | INCONSISTENT |
| `RELEASED` | matching final state | CONSISTENT |
| `RELEASED` | non-final state that this release can complete | RECOVERABLE |
| `RELEASED` | anything else | INCONSISTENT |
| not `RELEASED` | any final state | INCONSISTENT |
| none | any | INCONSISTENT |
| `RELEASED` from `RESERVED` (never sent) | none | CONSISTENT |
| any other `DEMO_HARNESS` row | none | INCONSISTENT |
| active row of another strategy | none | UNATTRIBUTED |

Symbol, magic, volume, risk, margin, policy id and both fingerprints must also match.

| Result | Effect |
|---|---|
| CONSISTENT | Continue |
| RECOVERABLE | Reconciliation may run. Submissions blocked |
| UNATTRIBUTED, UNREADABLE | Submissions blocked, reconciliation reports failure. No HALT, because the cause may be a healthy strategy or a busy lock |
| INCONSISTENT | HALT. Everything kept as found |

`PREPARED` does not prove that no order was sent, because later records may have been lost. The startup report, the submission check and reconciliation therefore raise HALT (`PREPARED_OUTCOME_UNCERTAIN`) and keep the reservation and the record. The record also blocks every Stop-Limit submission by itself, so a HALT that could not be stored does not open the way after a restart. There is no release tool for this state.

An orphan has no release tool. Releasing one needs an owner decision and a separate change.

## 6. HALT

### Raising

The session latch is set first, then the `.kill` and `.halt` markers, then the ledger event. Each raise adds a line to a marker instead of replacing it, and retries for about 100 ms if the file is busy. If every write fails, the program stays halted, prints an error, reports `HALT_ACTIVE_IN_MEMORY_ONLY`, and tries again at every later ledger transaction.

A raise takes the account lock for the ledger event. If the lock is busy, the markers are still written, without the lock, and the raiser is told that a broker request may already be in flight.

`halt_sources` in the harness log shows where a HALT is stored: `KILL_MARKER`, `HALT_MARKER`, `LEDGER`, `NOT_STORED_ON_DISK`, `THIS_PROGRAM`.

### Clearing

Operator call `ClearMasterKillSwitch` only. No program in this repository calls it. The markers and the ledger size are read before waiting for the lock. Anything newer wins.

| Step | If it stops after this step |
|---|---|
| 1. Take the lock. Refuse if the ledger changed while waiting | HALT on |
| 2. Make sure the ledger itself says HALT | HALT on |
| 3. Rename `.kill` to `.kill.claimed`, compare it with step 0 | HALT on (ledger) |
| 4. The same for `.halt` | HALT on (ledger) |
| 5. Append `CLEAR` | Clear is complete on disk |
| 6. Read the ledger back and look for new markers. If any: record HALT again, abandon | As step 5, or HALT on if a new marker exists |
| 7. Delete the two `.claimed` copies, reset the latches | Complete |

If a step fails, the markers are put back and the latch stays. A HALT raised without the lock during a clear either changes a claimed marker, which then no longer matches, or creates a new one. Both keep HALT on. A raise after step 6 leaves its markers, so HALT is on everywhere even though the clear reports success.

Nothing reads a leftover `.claimed` file. Do not delete it by hand.

### Submitting

Directly before each entry `OrderSend`, both adapters call `BeginBrokerSubmission`. It takes the account lock, replays the ledger, requires the reservation to be `SUBMITTED`, and looks at the markers last. The lock is held until `OrderSend` returns. If refused, nothing is sent and the reservation is released.

| HALT raised | Request | Afterwards |
|---|---|---|
| Before or after the reservation, after `MarkSubmitted`, after `SENDING`, inside the gate before the last look | Not sent | Released, or blocked before that |
| After the last look, during or after `OrderSend` | Sent | HALT on. Reconcile. A sent request cannot be recalled |

The gap between the last look and `OrderSend` cannot be closed with files: a raiser that cannot get the lock writes its marker anyway, by design. Closing and cancelling are not gated, because they reduce risk.

## 7. Setup and the audit record

Script: `MQL5\Scripts\STR1_PolicyBinding_Setup.mq5`. It cannot trade, clear HALT, rebind a policy, or delete or overwrite a file.

1. The owner enters the login, policy id and all 13 limits. The defaults are invalid on purpose (`-1`, `0`, empty).
2. `PREVIEW` (default) checks everything and shows the complete configuration and its fingerprint. It writes nothing.
3. `COMMIT` also needs the fingerprint typed back, the phrase `BIND_STR1_POLICY_FOR_THIS_DEMO_ACCOUNT`, the declaration that the account was never used by STR1, and Yes in a dialog whose default is No.
4. It refuses if the account is not Tickmill DEMO in USD with hedging, is not flat, shows any past order or trade, or has any existing STR1 file.
5. Write order: intent, locks, empty ledger, empty journal, policy, four witness files in the terminal's own folder, audit. Each data file is written under a temporary name, read back, then moved into place without overwriting.

**What this does and does not guarantee.** Setup is a sequence of separate steps, not one atomic operation.

| Claim | Basis |
|---|---|
| An existing file is not overwritten | Documented: `FileMove` without `FILE_REWRITE` returns false if the target exists |
| The content was readable after writing | Checked by read-back. This can come from the operating system's cache |
| A run that stopped part-way is detected and not repeated | Tested by killing the process at 11 stages |
| The move itself is all-or-nothing | **Not documented** by MQL5. No partial file was seen in tests |
| Data survives power loss | **Not guaranteed, not tested.** `FileFlush` returns nothing and its page makes no such promise |
| Behaviour when another program has the file open | **Not documented** for `FileMove` and `FileDelete` |

**Schema.** One CR LF record with 28 fields: schema, stage, setup id, tool version, account key, company, server, currency, account mode, policy id, 13 limits, fingerprint, classification, server time, local time, checksum. The login is not stored in clear text. The account key and fingerprint are derived from it with a non-cryptographic hash, so treat the file as private.

| State on disk | Meaning |
|---|---|
| No intent, no audit | Never set up |
| Intent without audit | Interrupted. The script refuses to run again. Owner review |
| Both, matching each other, the account and the policy file | Valid |
| Anything else | Invalid. New exposure blocked |

The record shows that explicit setup finished. It does not show that later ledger or journal content is healthy, and it authorises nothing. The checksum detects damage, not deliberate forgery.

## 8. Tests

| Level | What | Where |
|---|---|---|
| Unit-tested | Source-policy checks and lifecycle model | `tests/` (Python) |
| Native-terminal-tested, faults simulated | 18 cases, 238 assertions, on the real classes | `STR1_PersistenceIntegrity_FaultInjectionTests.mq5`, local and CI |
| Native-terminal-tested, faults simulated | 72 assertions, release protocol | `STR1_ReleaseProtocol_FaultInjectionTests.mq5`, local and CI |
| Native-terminal-tested, **broker simulated** | 30 cases, 420 assertions: the real submit, cancel, close and reconcile code | `STR1_Lifecycle_FaultInjectionTests.mq5`, local and CI |
| Native-terminal-tested, **broker, dialogs, alerts and timer simulated** | 12 cases, 135 assertions: the DEMO harness file itself | `STR1_HarnessActions_FaultInjectionTests.mq5`, local; CI once pushed |
| Two terminals at once | HALT raised by a second terminal during a submission (2 stages) and during a clear (4 stages) | Local only (Wine) |
| Process-kill-tested | SIGKILL of the terminal at 11 setup stages and 7 clear stages, then a fresh terminal checks the files | Local only (Wine) |
| Not tested | Power loss; any broker behaviour; the setup script's dialog on a real account | — |

The simulated broker (`STR1_FakeBroker.mqh`) replaces every terminal and trade function at compile time. It is empty unless `STR1_FAULT_INJECTION` is defined, and only the two test scripts include it. Its answers are our assumptions about a broker, not evidence about Tickmill.

## 9. Known limits

Both files lost or rolled back, incomplete history and other order senders: `OPERATING_SAFETY.md`.

- **Accounts with history but no audit record** can be read, reconciled and cancelled. New exposure is blocked, and there is no way to adopt them. Use a fresh DEMO account or decide on an adoption process.
- **Rebinding a policy** makes the audit record differ from the policy, so new exposure is blocked afterwards.
- If all HALT writes fail **and** the terminal then stops before storage works again, the next start cannot know about the HALT. Since harness 1.005 that start may not open anything, because the run is already recorded (`OPERATING_SAFETY.md` section 6).
- A clear done by one running program does not reset the latch in another. That program stays halted and shows `CLEARED_ON_DISK_BUT_STILL_HALTED_HERE_RESTART_THIS_PROGRAM`.
- A HALT raised between the last look at the gate and `OrderSend` does not stop that request.
- While a request is being sent the account lock is held. Other programs' ledger transactions can fail as busy and must be repeated.
- A HALT between reserving and submitting can leave a `RESERVED` orphan. It has no release tool (D18), and it blocks clearing.
- A HALT marker beside an empty ledger refuses to load, by design.
- If a complete final record is removed cleanly, only the other file can reveal it.
- A clock that ran far ahead once blocks new exposure until real time catches up.
- MQL5 reports no result for a flush, so durability beyond the operating system's cache is not proven.
- **HALT binds only programs that use this governor.** E0 did not; since version 1.001 it cannot send. Older compiled files and manual trading are not bound (`OPERATING_SAFETY.md` section 1).
