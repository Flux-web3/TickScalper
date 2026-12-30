"""Execute one compiled fault-injection EX5 offline and judge it (see SUITES).

Runs on Windows (CI) or a Windows Python under Wine. It starts a NEW, empty,
portable terminal directory holding only terminal64.exe, the installer's static
symbol definitions and the EX5: no account, credentials or saved settings. Networking for that
executable is blocked first. MT5's first-launch "open an account" wizard is
CANCELLED, never accepted.

The verdict comes only from the result file the script writes, compared with
the pinned case list below. The terminal exit code is recorded but not judged:
the script's OnStart is void, so MT5 returns an arbitrary value for it.
Faults are simulated; this is not evidence of broker behaviour or of recovery
from a real terminal crash.
"""
import argparse
import collections
import ctypes
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import time

RELEASE = "STR1_ReleaseProtocol_FaultInjectionTests"
INTEGRITY = "STR1_PersistenceIntegrity_FaultInjectionTests"
LIFECYCLE = "STR1_Lifecycle_FaultInjectionTests"  # simulated broker
HARNESS = "STR1_HarnessActions_FaultInjectionTests"  # the DEMO harness itself, simulated broker
HARNESS_SOURCE = "TickScalper_E1_StopLimit_DemoHarness.mq5"  # included by that script
SIGNAL = "STR1_StrategySignal_FaultInjectionTests"  # signal gate, simulated broker
SCRIPT = RELEASE  # replaced by --suite
INCLUDES = ("STR1_ExecutionContracts.mqh", "STR1_AccountRiskGovernor.mqh",
            "STR1_PendingOrderJournal.mqh", "STR1_PendingStopLimitAdapter.mqh",
            "STR1_SetupAudit.mqh", "STR1_PolicySetup.mqh", "STR1_FaultTestAccount.mqh",
            "STR1_ExecutionAdapter.mqh", "STR1_FakeBroker.mqh",
            "STR1_EvidenceLog.mqh", "STR1_RunRegister.mqh", "STR1_ChartRegister.mqh",
            "STR1_BrokerGate.mqh", "STR1_ChartProtection.mqh",
            "STR1_StrategySignal.mqh", "STR1_StrategySignalVectors.mqh")
# Case -> exact number of assertions. A missing, extra or short case fails.
SUITES = {RELEASE: {
    "T01_prepared_recovery_never_releases": 5,
    "T02_restart_after_release_before_journal_completion": 11,
    "T03_journal_short_write_at_completion": 6,
    "T04_ledger_append_failure_keeps_reservation": 7,
    "T05_ledger_short_write_fails_closed": 5,
    "T06_duplicate_release_requests": 5,
    "T07_corrupt_release_record": 5,
    "T08_conflicting_release_record": 3,
    "T08b_flat_release_position_mismatch": 2,
    "T09_lock_acquisition_failure": 5,
    "T10_real_lock_contention_and_retry_timing": 6,
    "T11a_pending_no_fill_committed_redo": 1,
    "T11b_flat_position_committed_redo": 1,
    "T11c_definitive_rejection_committed_redo": 1,
    "T11d_uncommitted_rejection_not_released_in_recovery": 1,
    "T12_repeated_passes_after_failed_persistence": 4,
    "T13_single_instance_lock_semantics": 4,
}, INTEGRITY: {
    "D09_incomplete_final_record": 18,
    "D10_truncated_identifiers": 5,
    "D11_nul_and_non_text_bytes": 17,
    "D12_missing_or_empty_history": 16,
    "D13_ledger_journal_pairs": 21,
    "D14_time_moves_backwards": 12,
    "D16_failed_halt_writes": 24,
    "D17_operator_clear_sequence": 19,
    "D17_halt_raised_during_clear": 41,
    "D17_second_running_program": 5,
    "D18_orphaned_reservation": 5,
    "D19_no_implicit_policy_binding": 5,
    "S1_setup_refusals_write_nothing": 12,
    "S2_setup_commit_and_duplicate": 8,
    "S3_setup_stopped_at_each_stage": 11,
    "S4_audit_record_validation": 12,
    "T3_invalid_leg_refused_before_reservation": 3,
    "E1_lifetime_limit_and_market_entry_off": 4,
}, LIFECYCLE: {
    "L01_accept_activate_fill_close": 8,
    "L02_rejected_or_failed_check": 3,
    "L03_ambiguous_answer": 5,
    "L04_partial_fill": 4,
    "L05_cancel_and_expiry": 6,
    "L06_filled_and_closed_while_away": 2,
    "L07_halt_race_stop_limit": 27,
    "L08_halt_race_market": 21,
    "L09_submission_gate": 12,
    "L10_program_stops_during_submission": 4,
    "L11_market_entry_and_close": 7,
    "L12_simulation_complete": 1,
    "L13_prepared_order_sent_evidence_lost": 14,
    "L14_prepared_repeats_and_second_order": 6,
    "L15_prepared_missing_or_malformed_records": 5,
    "L16_prepared_halt_cannot_be_stored": 4,
    "L17_daily_loss_and_cash_movements": 29,
    "L18_daily_result_unknown_day_boundary_restart": 15,
    "L19_ended_order_with_unexplained_volume": 19,
    "L20_pending_order_lifetime": 12,
    "L21_both_records_lost": 21,
    "L22_daily_loss_halt_not_stored": 4,
    "L23_one_account_one_run": 15,
    "L24_risk_per_trade_of_the_chart": 18,
    "L25_loss_cap_of_the_chart": 13,
    "L26_answers_to_the_closing_request": 32,
    "L27_loss_cap_and_records": 13,
    "L28_broker_gate": 11,
    "L29_owner_reconciles_a_close_by_hand": 56,
    "L30_late_fill_and_reopened_position": 33,
}, HARNESS: {
    "H01_start_refused": 26,
    "H02_observe_only": 6,
    "H03_submit_refused": 21,
    "H04_submit_and_finish": 11,
    "H05_loss_cap": 12,
    "H06_protection_interrupted": 4,
    "H07_protect_chart": 7,
    "H08_cancel": 18,
    "H09_reconcile_closed_position": 17,
    "H10_preflight": 4,
    "H11_halt_and_records_at_start": 8,
    "H12_simulation_complete": 1,
}, SIGNAL: {
    "G01_same_answers_as_the_reference_model": 3,
    "G02_what_was_checked_is_what_is_handed_over": 8,
    "G03_governor_and_adapter_on_the_simulated_broker": 12,
    "G04_the_governor_keeps_the_last_word": 6,
}}
EXPECTED = SUITES[SCRIPT]


class Failure(Exception):
    pass


def sha256(path):
    return hashlib.sha256(pathlib.Path(path).read_bytes()).hexdigest().upper()


def judge(text):
    """Return (per-case counts, problems) for the script's result text."""
    problems, counts = [], collections.OrderedDict()
    lines = [line for line in text.splitlines() if line.strip()]
    passed = failed = 0
    for line in lines[:-1]:
        parts = [part.strip() for part in line.split(" | ")]
        if len(parts) < 3 or parts[0] not in ("PASS", "FAIL"):
            problems.append("unrecognised result line: " + line)
            continue
        case = counts.setdefault(parts[1], [0, 0])
        if parts[0] == "PASS":
            passed += 1
            case[0] += 1
        else:
            failed += 1
            case[1] += 1
            problems.append("failed assertion: " + line)
    for name, expected in EXPECTED.items():
        actual = sum(counts.get(name, (0, 0)))
        if actual != expected:
            problems.append(f"{name}: {actual} assertions ran, expected {expected}")
    problems += [f"unexpected case: {name}" for name in counts if name not in EXPECTED]
    expected_summary = (f"SUMMARY | pass={sum(EXPECTED.values())} fail=0 | orders_total=0 "
                        "positions_total=0 account_login_present=false")
    summary = lines[-1].strip() if lines else ""
    if summary != expected_summary:
        problems.append(f"summary is {summary!r}, expected {expected_summary!r}")
    if passed != sum(EXPECTED.values()) or failed:
        problems.append(f"counted pass={passed} fail={failed}, expected pass={sum(EXPECTED.values())} fail=0")
    return counts, problems


def verify_sources(args):
    """The staged sources must be the commit's blobs, and the EX5 their compile."""
    blobs = {}
    for line in pathlib.Path(args.git_tree).read_text(encoding="utf-8-sig").splitlines():
        meta, name = line.split("\t", 1)
        blobs[name.rsplit("/", 1)[-1]] = meta.split()[2]
    staged = [args.mql5_root / "Scripts" / "TickScalper" / (SCRIPT + ".mq5")]
    staged += [args.mql5_root / "Include" / "STR1" / "Execution" / name for name in INCLUDES]
    if SCRIPT == HARNESS:
        staged.append(args.mql5_root / "Experts" / "TickScalper" / HARNESS_SOURCE)
    for path in staged:
        data = path.read_bytes().replace(b"\r\n", b"\n")
        blob = hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()
        if blobs.get(path.name) != blob:
            raise Failure(f"{path.name}: staged blob {blob} is not the commit's {blobs.get(path.name)}")
        print(f"SOURCE | {path.name} | git-blob={blob} (matches commit) | sha256-LF={hashlib.sha256(data).hexdigest()}")
    verdict = args.compile_verdict.read_text(encoding="utf-8-sig")
    for needed in ("Compiler errors: 0", "Compiler warnings: 0",
                   "Source SHA256: " + sha256(staged[0]), "EX5 SHA256: " + sha256(args.ex5)):
        if needed not in verdict:
            raise Failure("compile verdict does not contain: " + needed)
    print("EX5 | sha256=" + sha256(args.ex5) + " (the EX5 compiled from the sources above)")


def block_network(directory, terminal):
    """Block the terminal's outbound traffic; prove the mechanism on a canary."""
    canary = directory / "canary-curl.exe"
    shutil.copy2(pathlib.Path(os.environ["SystemRoot"]) / "System32" / "curl.exe", canary)
    probe = [str(canary), "-sS", "-o", "NUL", "--max-time", "15", "https://github.com"]
    if subprocess.run(probe).returncode != 0:
        raise Failure("network canary could not connect before blocking; isolation cannot be proven")
    rule = "; ".join(
        ["$ErrorActionPreference='Stop'", "Set-NetFirewallProfile -All -Enabled True"] +
        [f"New-NetFirewallRule -DisplayName 'STR1 offline {path.name}' -Direction Outbound "
         f"-Program '{path}' -Action Block -Profile Any | Out-Null" for path in (terminal, canary)])
    subprocess.run(["powershell", "-NoProfile", "-Command", rule], check=True)
    if subprocess.run(probe).returncode == 0:
        raise Failure("network canary still connects after the block rule")
    print("NETWORK | outbound blocked for the test terminal; identical rule proven on a canary")


def cancel_dialogs(pid, seen):
    """Send Cancel (never OK/Next) to modal dialogs owned by our terminal."""
    user32 = ctypes.windll.user32
    callback = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    for function in (user32.GetClassNameW, user32.GetWindowTextW):
        function.argtypes = [ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_int]
    user32.GetWindowThreadProcessId.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
    user32.IsWindowVisible.argtypes = [ctypes.c_void_p]
    user32.GetDlgItem.argtypes = [ctypes.c_void_p, ctypes.c_int]
    user32.GetDlgItem.restype = ctypes.c_void_p
    user32.PostMessageW.argtypes = [ctypes.c_void_p, ctypes.c_uint, ctypes.c_void_p, ctypes.c_void_p]

    def visit(window, _):
        owner = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(window, ctypes.byref(owner))
        name = ctypes.create_unicode_buffer(64)
        user32.GetClassNameW(window, name, 64)
        if owner.value == pid and name.value == "#32770" and user32.IsWindowVisible(window) \
                and user32.GetDlgItem(window, 2):
            title = ctypes.create_unicode_buffer(256)
            user32.GetWindowTextW(window, title, 256)
            if window not in seen:
                seen.add(window)
                print(f"DIALOG | cancelled | title={title.value!r}")
            user32.PostMessageW(window, 0x0111, 2, None)  # WM_COMMAND, IDCANCEL
        return True

    user32.EnumWindows(callback(visit), None)


def execute(args, directory):
    terminal = directory / "terminal64.exe"
    shutil.copy2(args.terminal, terminal)
    scripts = directory / "MQL5" / "Scripts"
    scripts.mkdir(parents=True)
    shutil.copy2(args.ex5, scripts / (SCRIPT + ".ex5"))
    # Symbol definitions shipped by the installer for "no account" (login 0).
    # Without them the chart, and therefore the script, never starts.
    symbols = pathlib.Path("Bases", "Default", "Symbols", "symbols-0.dat")
    # They sit beside terminal64.exe or in the initialised data directory.
    found = [root / symbols for root in (args.terminal.parent, args.mql5_root.parent) if (root / symbols).is_file()]
    if not found:
        raise Failure("installer symbol definitions (symbols-0.dat) not found")
    print("SYMBOLS | " + str(found[0]))
    (directory / symbols).parent.mkdir(parents=True)
    shutil.copy2(found[0], directory / symbols)
    config = directory / "offline.ini"
    config.write_text("[Experts]\nAllowLiveTrading=0\nAllowDllImport=0\n[StartUp]\n"
                      f"Script={SCRIPT}\nSymbol=EURUSD\nPeriod=M1\nShutdownTerminal=1\n")
    if args.network_blocked_externally:
        print("NETWORK | blocked by the caller (local run only)")
    else:
        block_network(directory, terminal)

    result = pathlib.Path(os.environ["APPDATA"]) / "MetaQuotes" / "Terminal" / "Common" / "Files" / (SCRIPT + ".result.txt")
    if result.exists():  # never judge an earlier run's output
        os.replace(result, str(result) + ".previous")
    process = subprocess.Popen([str(terminal), "/portable", "/config:" + str(config)], cwd=directory)
    deadline, seen = time.monotonic() + args.timeout, set()
    try:
        while process.poll() is None:
            if time.monotonic() > deadline:
                raise Failure(f"terminal did not finish within {args.timeout} s (incomplete execution)")
            cancel_dialogs(process.pid, seen)
            time.sleep(1)
    finally:
        if process.poll() is None:
            process.kill()
            process.wait(20)
        log = "\n".join(path.read_text(encoding="utf-16", errors="replace")
                        for path in sorted((directory / "logs").glob("*.log")))
        (args.out / (args.prefix + "-terminal.log")).write_text(log, encoding="utf-8")
        print("--- terminal log ---\n" + log + "\n--- end terminal log ---")
    print(f"TERMINAL | exit={process.returncode} (recorded, not judged: OnStart is void)")
    if not result.exists():
        raise Failure("the script wrote no result file (incomplete execution)")
    text = result.read_text(encoding="ascii", errors="replace")
    (args.out / (args.prefix + "-results.txt")).write_text(text, encoding="utf-8")
    if not re.search(r"script " + SCRIPT + r" .*loaded successfully", log):
        raise Failure("terminal log does not show the script loading")
    if re.search(r"authorized on|\tNetwork\t|\tTrades\t", log):
        raise Failure("terminal log shows account, server or trade activity")
    return text


def main():
    global SCRIPT, EXPECTED
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("terminal", "ex5", "mql5-root", "git-tree", "compile-verdict", "out", "work"):
        parser.add_argument("--" + name, type=pathlib.Path, required=True)
    parser.add_argument("--suite", choices=sorted(SUITES), default=RELEASE)
    parser.add_argument("--prefix", default="fault-injection", help="name prefix of the output files")
    parser.add_argument("--timeout", type=int, default=420)
    parser.add_argument("--network-blocked-externally", action="store_true")
    args = parser.parse_args()
    SCRIPT, EXPECTED = args.suite, SUITES[args.suite]
    sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
    print("COMMIT | " + os.environ.get("GITHUB_SHA", "local") + " | PR head " + os.environ.get("PR_HEAD_SHA", "n/a"))
    counts, problems = {}, []
    try:
        verify_sources(args)
        text = execute(args, pathlib.Path(tempfile.mkdtemp(prefix="str1fi", dir=args.work)).resolve())
        print(text)
        counts, problems = judge(text)
    except (Failure, OSError, subprocess.SubprocessError) as error:
        problems.append(f"{type(error).__name__}: {error}")
    for name, (passed, failed) in counts.items():
        print(f"CASE | {name} | pass={passed} fail={failed} expected={EXPECTED.get(name, 0)}")
    for problem in problems:
        print("PROBLEM | " + problem)
    total_pass = sum(value[0] for value in counts.values())
    total_fail = sum(value[1] for value in counts.values())
    verdict = "FAILED" if problems else "PASSED"
    print(f"NATIVE FAULT INJECTION {verdict} | executed cases={len(counts)}/{len(EXPECTED)} "
          f"assertions pass={total_pass} fail={total_fail} expected={sum(EXPECTED.values())}")
    (args.out / (args.prefix + "-execution-verdict.json")).write_text(json.dumps({
        "verdict": verdict, "cases": len(counts), "pass": total_pass, "fail": total_fail,
        "expected_assertions": sum(EXPECTED.values()), "problems": problems,
        "commit": os.environ.get("GITHUB_SHA", "local"), "ex5_sha256": sha256(args.ex5),
        "evidence": "simulated persistence faults, real MQL5 code, offline terminal, no account"
                    + ("; every broker answer is SIMULATED" if SCRIPT in (LIFECYCLE, HARNESS) else "")},
        indent=2), encoding="utf-8")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
