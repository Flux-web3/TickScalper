# Session lifecycle evidence (D16): design for owner decision

Status: **replaced by a stricter variant in harness 1.005.** The run register records `OPEN` before exposure as proposed in section 2, but has no `CLOSE` or `ACKNOWLEDGE`: a used account never trades again after a restart. Rules: `OPERATING_SAFETY.md` section 6. The rest of this file is kept as the reasoning; its file format was not built.

## 1. The gap

1. A program raises HALT. The latch is set in memory.
2. Both marker writes and the ledger write fail (disk full, permission change, folder removed).
3. The terminal stops before storage works again.
4. The next start finds no marker and no HALT event, and treats the account as not halted.

PR #35 narrows this: the program keeps retrying the write on every ledger transaction, prints an error, and shows `NOT_STORED_ON_DISK`. It does not close it. **The current files cannot prove that the previous session ended safely.** They record HALTs and reservations, not whether a program was running or how it ended. No change that relies on writing something *after* storage has failed can fix this.

## 2. Principle

Write the evidence **before** exposure, while storage works. "Open without a matching close" then means uncertain. A HALT that could not be stored needs no write at all: the close record is simply never written.

## 3. Record

New append-only file per account: `Common\Files\TickScalper\Sessions\<account key>.events`. CR LF, one record per line, same lock and full-replay rules as the ledger.

`STR1SESS1|event|session id|sequence|program|build|server time|local time|ledger size|ledger checksum|journal size|journal checksum|reason|line checksum`

| Event | Written by | Meaning |
|---|---|---|
| `GENESIS` | The owner's setup script | First record. Carries the setup id |
| `OPEN` | A program, before its first new exposure | From now on the session is uncertain until closed |
| `CLOSE` | The same program, at an orderly stop | Clean end, verified |
| `ACKNOWLEDGE` | Operator only, with a typed phrase | The operator reviewed an unclean end |

## 4. Rules

**Open.** Under the account lock: replay the file, apply the table below, append `OPEN`, flush, close, read it back. If any step fails, refuse new exposure. `OBSERVE_ONLY`, reconcile and cancel do not need a session.

**Close.** Write `CLOSE` only if all hold: no latch, no unstored HALT, no marker, no ledger HALT, gate closed, no `UNKNOWN` or `SUBMITTED` reservation, ledger and journal consistent and read back. Otherwise write nothing.

**Start.**

| Found | New exposure |
|---|---|
| Last session closed; ledger and journal match the recorded size and checksum | Allowed |
| `OPEN` without `CLOSE`, owner not provably alive | Refused: `PREVIOUS_SESSION_UNCLEAN` |
| Ledger or journal changed since the last `CLOSE` | Refused: something ran without session evidence |
| File missing, unreadable, torn or out of sequence | Refused |

**Acknowledge.** Allows the next `OPEN` only. It never clears a HALT, releases a reservation or changes a policy.

**Why this closes the gap.** In section 1, step 2 also prevents or forbids `CLOSE`. The next start sees `OPEN` without `CLOSE` and refuses, whether or not any HALT write worked.

## 5. Open technical questions

| Question | Why it matters | Proposal |
|---|---|---|
| Several programs on one account | Another program's `OPEN` may be alive, not crashed | Each session holds an exclusive file open. Observed on Windows and Wine that a killed process releases it; MQL5 does not document it. Simplest first version: allow one submitting program per account |
| Stop handler not run or cut short | Normal reboots and terminal updates may look unclean | Accept. A false refusal costs a review; the opposite costs an unnoticed HALT |
| Power loss | `OPEN` itself may be lost. MQL5 gives no durability guarantee | The ledger comparison catches it only if the ledger write survived. Remains unproven |
| Deliberate editing | Checksums detect damage, not forgery | Out of scope |

## 6. Compatibility and migration

| Case | Effect |
|---|---|
| Ledger, journal, marker, policy and audit formats | Unchanged |
| Older build run afterwards | Ignores the file. Its ledger changes make the next start refuse, which is the wanted result |
| Account set up before this change | No `GENESIS`: new exposure refused until an operator adopts it with `ACKNOWLEDGE` |
| Return to the older build | Works, and loses this protection |

No owner setup should have been run yet. **Deciding before setup avoids any migration.**

## 7. Alternatives rejected

| Alternative | Reason |
|---|---|
| Raise a ledger HALT at every start, clear it at every clean stop | The program would clear HALTs itself. Clearing is operator-only |
| New record type inside the ledger | Changes the ledger format; older builds would refuse the ledger |
| Treat every restart as unclean, without a file | Safe, but a program cannot tell a restart from a first start without evidence |
| Read the terminal's log | Not a controlled format; same storage |

## 8. Acceptance tests

Fail each write in turn; kill at every stage of open, close and acknowledge; all HALT writes fail, then kill, then restart must refuse; two programs; older build in between; torn, missing and reordered records. Each guard needs a mutation that fails.

## 9. Owner decisions

1. Approve the new file and the four events?
2. One submitting program per account at first?
3. Is a review after every unclean stop, including reboots, acceptable?
4. Implement before owner setup? **Recommended: yes.**

Until then: if the log shows `COULD NOT BE WRITTEN TO EITHER MARKER FILE`, or a terminal stopped unexpectedly, do not submit until the account has been reviewed.
