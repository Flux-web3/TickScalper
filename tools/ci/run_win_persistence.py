"""Offline Windows persistence experiment. No account, no broker, no order code.

Starts new, empty portable terminals (outbound network blocked) that run
WinPersistenceProbe, records the terminal's file system calls with Process
Monitor and lists, for every probe step, the exact calls on the test files.
A process kill does NOT simulate a power loss and is never reported as one.
"""
import argparse, csv, json, os, pathlib, re, shutil, subprocess, sys, tempfile, time
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import run_offline_fault_injection as offline

NAME = "WinPersistenceProbe"
COMMON = pathlib.Path(os.environ["APPDATA"]) / "MetaQuotes" / "Terminal" / "Common" / "Files" / "WINX"
KEEP = ("CreateFile", "WriteFile", "FlushBuffersFile", "SetRenameInformationFile",
        "SetEndOfFileInformationFile", "SetDispositionInformationFile", "SetDispositionInformationEx",
        "SetRenameInformationEx", "LockFile", "UnlockFileSingle", "CloseFile")


def terminal_dir(args):
    d = pathlib.Path(tempfile.mkdtemp(prefix="winx", dir=args.work)).resolve()
    shutil.copy2(args.terminal, d / "terminal64.exe")
    (d / "MQL5" / "Scripts").mkdir(parents=True)
    shutil.copy2(args.ex5, d / "MQL5" / "Scripts" / (NAME + ".ex5"))
    symbols = pathlib.Path("Bases", "Default", "Symbols", "symbols-0.dat")
    source = next(r / symbols for r in (args.terminal.parent, args.data) if (r / symbols).is_file())
    (d / symbols).parent.mkdir(parents=True)
    shutil.copy2(source, d / symbols)
    (d / "offline.ini").write_text(
        "[Experts]\nAllowLiveTrading=0\nAllowDllImport=0\n[StartUp]\n"
        f"Script={NAME}\nSymbol=EURUSD\nPeriod=M1\nShutdownTerminal=1\n")
    if not args.rehearsal:
        offline.block_network(d, d / "terminal64.exe")
    return d


def start(d, mode):
    (COMMON / "mode.txt").write_text(mode + "\n")
    return subprocess.Popen([str(d / "terminal64.exe"), "/portable", "/config:" + str(d / "offline.ini")], cwd=d)


def wait_result(process, mode, timeout, until_exit=True):
    result, seen, end = COMMON / f"result_{mode}.txt", set(), time.monotonic() + timeout
    while time.monotonic() < end:
        offline.cancel_dialogs(process.pid, seen)
        if result.exists() and (not until_exit or process.poll() is not None):
            time.sleep(1)
            text = result.read_text(errors="replace")
            print(f"--- {mode} ---\n{text}")
            return text
        time.sleep(0.5)
    process.kill()
    raise offline.Failure(f"{mode}: no result within {timeout} s")


def control():
    """Calls that must appear in the trace; otherwise an absent flush means nothing."""
    path = COMMON / "CONTROL_fsync.txt"
    with open(path, "wb", buffering=0) as f:
        f.write(b"x")
        os.fsync(f.fileno())  # FlushFileBuffers


def read_trace(path, pid):
    """Rows of the terminal (and the control file) that concern WINX, in time order."""
    rows, total, everyone = [], 0, []
    with open(path, encoding="utf-8-sig", newline="") as f:
        for r in csv.DictReader(f):
            total += 1
            if "\\WINX\\" in r["Path"]:
                everyone.append([r["Process Name"], r["PID"], r["Operation"], r["Path"], r["Result"], r["Detail"]])
            if "\\WINX\\" in r["Path"] and r["Operation"] in KEEP and \
                    (r["PID"] == str(pid) or "CONTROL_" in r["Path"]):
                rows.append((r["Operation"], r["Path"].rsplit("\\", 1)[-1], r["Result"], r["Detail"]))
    # Kept whatever the verdict is, so that a failed run can still be examined.
    with open(path.with_name("trace-winx.txt"), "w", encoding="utf-8") as f:
        f.writelines(" | ".join(row) + "\n" for row in everyone)
    print(f"TRACE | rows={total} on test files={len(everyone)} terminal pid={pid} kept={len(rows)}")
    return rows


def by_step(rows):
    """Split rows at the marker files that the probe creates."""
    steps, step = {}, "before"
    for operation, name, result, detail in rows:
        if name.startswith("MARK_"):
            step = name[5:]
            steps.setdefault(step, [])
        elif not name.startswith(("CONTROL_", "mode.txt", "result_")):
            steps.setdefault(step, []).append([operation, name, result, detail])
    return steps


def judge_trace(rows):
    if not any(o == "FlushBuffersFile" and n.startswith("CONTROL_") for o, n, _, _ in rows):
        return {}, ["the control flush is not in the trace: an absent flush cannot be interpreted"]
    steps = by_step(rows)
    missing = [s for s in ("C_flush", "E_move", "H_commit_default", "L_commit_full", "P_commit_delete_full")
               if s not in steps]
    return steps, ["step not in the trace: " + s for s in missing]


def procmon(args, *options, wait=True):
    process = subprocess.Popen([str(args.procmon), "/AcceptEula", "/Quiet", "/Minimized", *options])
    if wait:
        process.wait(240)
    return process


def main():
    p = argparse.ArgumentParser(description=__doc__)
    for n in ("terminal", "ex5", "data", "out", "work"):
        p.add_argument("--" + n, type=pathlib.Path, required=True)
    p.add_argument("--procmon", type=pathlib.Path)
    p.add_argument("--rehearsal", action="store_true", help="Wine only: no Process Monitor, no firewall rule")
    args = p.parse_args()
    if not args.rehearsal and not args.procmon:
        p.error("--procmon is required")
    sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
    if COMMON.exists():
        raise SystemExit("refusing to run: " + str(COMMON) + " already exists")
    COMMON.mkdir(parents=True)
    args.out.mkdir(parents=True, exist_ok=True)
    problems, results, steps = [], {}, {}
    try:
        one, two = terminal_dir(args), terminal_dir(args)
        pml, trace = args.out / "trace.pml", args.out / "trace.csv"
        if args.procmon:
            procmon(args, "/BackingFile", str(pml), wait=False)
            procmon(args, "/WaitForIdle")
        control()
        process = start(one, "probe")
        results["probe"] = wait_result(process, "probe", 180)
        if args.procmon:
            procmon(args, "/Terminate")
            procmon(args, "/OpenLog", str(pml), "/SaveAs", str(trace))
            rows = read_trace(trace, process.pid)
            steps, bad = judge_trace(rows)
            problems += bad
            with open(args.out / "steps.txt", "w", encoding="utf-8") as f:
                for name, calls in steps.items():
                    f.write(f"== {name}\n" + "".join("   " + " | ".join(c) + "\n" for c in calls))
            for name, calls in steps.items():
                flushes = [c[1] for c in calls if c[0] == "FlushBuffersFile"]
                print(f"STEP | {name} | calls={len(calls)} flushes={len(flushes)} {flushes[:6]}")
        holder = start(one, "hold")
        results["hold"] = wait_result(holder, "hold", 90, until_exit=False)
        results["rival"] = wait_result(start(two, "rival"), "rival", 90)
        holder.kill()
        holder.wait(20)
        results["recover"] = wait_result(start(two, "recover"), "recover", 90)
        os.chmod(COMMON / "t.sqlite", 0o444)
        results["readonly"] = wait_result(start(two, "readonly"), "readonly", 90)
        os.chmod(COMMON / "t.sqlite", 0o644)
        for mode, text in results.items():
            if "login_present=false" not in text or "connected=0" not in text:
                problems.append(mode + ": an account or a connection was present")
    except (offline.Failure, OSError, subprocess.SubprocessError, StopIteration) as error:
        problems.append(f"{type(error).__name__}: {error}")
    (args.out / "report.json").write_text(json.dumps(
        {"environment": "WINE REHEARSAL" if args.rehearsal else "Windows", "results": results,
         "steps": steps, "problems": problems, "power_loss": "NOT TESTED"}, indent=1), encoding="utf-8")
    for problem in problems:
        print("PROBLEM | " + problem)
    print("EXPERIMENT " + ("INCOMPLETE" if problems else "COMPLETE") + " | power loss: NOT TESTED")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
