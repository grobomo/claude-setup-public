#!/usr/bin/env python3
"""Watch gsu (claude-sudo-window) runs and queue a failed one for
Claude at once (#97). Read-only on the log; never runs anything.

A run fails when a step that is not a gsu-check exits non-zero, or
when the run was STOPPED. A gsu-check exiting 1 is a normal gate.
A run killed mid-step writes no step result (#231): it fails when
a gsu-ask's "Script done" line has a non-zero code and no step exit
follows (old logs; gsu-ask now runs script -q: no such line, #3858), or when it has no audit.md, its log has not changed for
GSU_STALE_SECS (300, user's choice on #231), and no gsu process is
running (GSU_PROC, matched with pgrep -f). While gsu runs, a quiet
log is normal (a gsu-ask waits for typing); its step limit kills a
hung step.
A plan with a "Covers: #N #M" line (#703) names the cards the run
applies: after an ok run each moves to Queued with a note; after a
failed or stopped run each gets a comment and stays. No line: none.
Each run folder is reported at most once (state file). A run that
finished with no failure gets one "finished" note on each issue
its plan titles name (#231).

Env: GSU_LOGROOT (default: gsu-path log), SECRETARY
(default: tools/secretary next to this repo), STATE_DIR, BOARD_CMD
(tools/board; empty: no card moves).
Exit: 0 ok (queued or nothing to do), 1 queueing failed.
"""
import os
import re
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "tools"))
from board_repo import full_ref  # noqa: E402  (#768)


def log_root():
    """Log dir: new name if present, else old (gsu-path, #1094)."""
    r = subprocess.run([os.path.join(HERE, "gsu-path"), "log"],
                       capture_output=True, text=True)
    return r.stdout.strip() or "/var/log/claude-sudo-window"


ROOT = os.environ.get("GSU_LOGROOT") or log_root()
SEC = os.environ.get("SECRETARY", os.path.join(HERE, "../../../tools/secretary"))
STATE = os.path.join(os.environ.get("STATE_DIR", os.path.expanduser(
    "~/.local/state/claude-setup")), "gsu-watch-seen")
STEP = re.compile(r"^== step (\d+) \(([\w-]+)[^)]*\): ")
EXIT = re.compile(r"^== step (\d+) exit (\d+)")
SKIP = re.compile(r"^== step \d+ skipped")
SKIP_FAIL = re.compile(r"^== step \d+ skipped \(check was fail\): "
                       r"echo QUEUE-RESULT (\d+)\b")  # #2023
AFTER_TRIES = int(os.environ.get("GSU_AFTER_TRIES", "3"))
DONE = re.compile(r'^Script done .*COMMAND_EXIT_CODE="(\d+)"')
STALE = int(os.environ.get("GSU_STALE_SECS", "300"))
PROC = os.environ.get("GSU_PROC", "claude-sudo-window grant")
TAIL = 30
AFTER = os.environ.get("APPROVAL_QUEUE_CMD",
                       os.path.join(HERE, "../../../tools/approval-queue"))
AFTER_STATE = os.path.join(os.path.dirname(STATE), "gsu-after-seen")
BOARD = os.environ.get("BOARD_CMD",
                       os.path.join(HERE, "../../../tools/board"))
PROMPT = "Enter. Your typing is not shown here (on purpose)."  # login prompt (#3486)
COVERS = re.compile(r"^Covers:[ \t]*(.*)$", re.M)


PLANS_DIR = os.environ.get("GSU_PLANS_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup/sudo-plans")
QUEUE_PLAN = "450-approval-queue.md"  # the plan approval-queue restages


def restaged(issues):
    """#4781: True when every failed card (ISSUES, "#1 #2") is a "## #N"
    section of the restaged queue plan: the next round already exists,
    the manager has nothing to add. No cards or no plan: False."""
    want = set(issues.split())
    try:
        text = open(os.path.join(PLANS_DIR, QUEUE_PLAN),
                    encoding="ascii", errors="replace").read()
    except OSError:
        return False
    have = {"#" + n for n in re.findall(r"^## #(\d+) ", text, re.M)}
    return bool(want) and want <= have


def failure(lines):
    """-> text naming the failed step, or None."""
    kind, step, aborted, last = {}, None, None, ""
    for l in lines:
        m = STEP.match(l)
        if m:
            last = ""
            kind[m.group(1)] = m.group(2)
            step = m.group(1)
            continue
        m = EXIT.match(l)
        if m:
            aborted = None  # the step reported its result
            if m.group(2) != "0" and kind.get(m.group(1)) not in ("gsu-check", "gsu-ask-check"):
                return f"step {m.group(1)} exit {m.group(2)}"
            continue
        m = DONE.match(l)
        if m and m.group(1) != "0":
            if last == PROMPT:  # #3486: ended at the typed-input prompt
                aborted = (f"run stopped while waiting for typed input in step "
                           f"{step} (exit {m.group(1)}, no step result)")
            else:
                aborted = f"run ended during step {step} (exit {m.group(1)}, no step result: aborted?)"
        elif l.strip():
            last = l.strip()
            if last.startswith("| "):  # #3858: real logs prefix lines "| "
                last = last[2:].strip()
        if l.startswith("== STOPPED"):
            return l[3:].strip()
    return aborted


def prompt_step(lines):
    """#3858: the last step, when it has no exit line and its output has
    the typed-input prompt; else None. gsu-ask runs script -q, so a
    killed run has no "Script done" line and ends here."""
    step, seen = None, False
    for l in lines:
        m = STEP.match(l)
        if m:
            step, seen = m.group(1), False
        elif EXIT.match(l):
            step = None
        else:
            t = l.strip()
            if t.startswith("| "):
                t = t[2:].strip()
            if t == PROMPT:
                seen = True
    return step if seen else None


def gsu_running():
    try:
        return subprocess.run(["pgrep", "-f", PROC],
                              capture_output=True).returncode == 0
    except OSError:
        return True  # cannot tell: do not raise a false alarm


def plan_info(path):
    """-> (title, "#1 #2"). A stacked plan.md starts with a blank line
    and "=== stacked plan: X.md ===", so use the "# " title lines."""
    try:
        heads = [l[2:].strip() for l in open(path, encoding="utf-8")
                 if l.startswith("# ")]
    except OSError:
        return "(plan not readable)", ""
    nums = []
    for h in heads:
        for n in re.findall(r"#(\d+)", h):
            if "#" + n not in nums:
                nums.append("#" + n)
    return " | ".join(heads) or "(no title)", " ".join(nums)


SEC_TIMEOUT = int(os.environ.get("SEC_TIMEOUT", "60"))


def run_sec(*args):
    """Run the secretary with a time limit: a hung one (DB lock) must not
    stall this watcher, or the FAILED alerts stop too. A timeout gives a
    result with returncode 124 and a short reason in stderr."""
    try:
        return subprocess.run([SEC, *args], capture_output=True, text=True,
                              timeout=SEC_TIMEOUT)
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(
            [SEC, *args], 124, "", f"secretary timed out after {SEC_TIMEOUT}s")


def sec(*args):
    """#430: tell the secretary (pending step list, wake). Never raises:
    the log watch must work without it."""
    try:
        return run_sec(*args).returncode == 0
    except OSError:
        return False


# #541: what `secretary say` prints when it will not bury a question.
REFUSED = "would hide the open question"
# #2010: what it prints when the claim gate refuses the text. Permanent too.
GATE_REFUSED = "refused by the evidence gate"
# #2010: fixed machine text: post with the voice the gate exempts (#1823).
VOICE = ("--as", "L4 service")


# #2226: `secretary gsu-done --text` refuses more than 300 chars.
TEXT_MAX = 300


def gsu_done(run, *args):
    """#2226: send gsu-done; on failure say why. -> sent?"""
    try:
        r = run_sec("gsu-done", run, *args)
    except OSError as e:
        why = str(e)
    else:
        if r.returncode == 0:
            return True
        why = (r.stderr or r.stdout or "").strip() or f"exit {r.returncode}"
    print("watch-gsu-runs: gsu-done failed:", why, file=sys.stderr)
    return False


def skip_text(lines):
    """#2023: "(check was ok)" skips are the normal other branch of a
    gate; only a "(check was fail)" skip means a check stopped a card."""
    failed = []
    for l in lines:
        m = SKIP_FAIL.match(l)
        if m and "#" + m.group(1) not in failed:
            failed.append("#" + m.group(1))
    n = sum(1 for l in lines if SKIP.match(l) and "(check was fail)" in l)
    if not n:
        return "every step passed"
    def text(k):  # name the first k cards, "and N more" for the rest
        if not failed:
            what = "a check failed"
        else:
            more = f" and {len(failed) - k} more" if k < len(failed) else ""
            what = "the check for " + " ".join(failed[:k]) + more + " failed"
        return f"stopped at a check: {what}, {n} step(s) skipped, nothing else failed"
    k = len(failed)
    while k > 0 and len(text(k)) > TEXT_MAX:  # #2226: secretary limit
        k -= 1
    return text(k)


def post_ok(run, d, lines, seen):
    """#231: a finished run with no failure -> one short note on each
    issue its plan names. A per-issue mark ("RUN#N") in the seen file
    stops repeats; a failed post is retried next pass. -> all posted?"""
    title, issues = plan_info(os.path.join(d, "plan.md"))
    when = f"{run[:4]}-{run[4:6]}-{run[6:8]} {run[9:11]}:{run[11:13]}"
    res = skip_text(lines)
    ok = True
    for n in issues.split():
        if run + n in seen:
            continue
        ref = full_ref(n)  # #768: OWNER/NAME#N, never a bare #N (#761)
        if not ref:
            print("watch-gsu-runs: post failed:", n, "no board repo (REPO=)",
                  file=sys.stderr)
            ok = False
            continue
        r = run_sec("say", *VOICE, ref,
                    f"gsu run {when} finished ({title}): {res}. "
                    "The audit record follows.")
        if r.returncode == 2 and REFUSED in r.stderr:
            # #541: a permanent refusal, not a glitch: retrying every
            # minute never helps. Count it as posted; gsu-done and the
            # audit record still reach the user.
            print(f"watch-gsu-runs: note skipped: {n} has an open question",
                  file=sys.stderr)
            seen.add(run + n)
            continue
        if r.returncode == 2 and GATE_REFUSED in r.stderr:
            # #2010: the same text is refused again every minute and
            # `after` never ran. Log it, count it as posted.
            print("watch-gsu-runs: note skipped (gate):", n,
                  r.stderr.strip(), file=sys.stderr)
            seen.add(run + n)
            continue
        if r.returncode != 0:
            print("watch-gsu-runs: post failed:", n, r.stderr.strip(), file=sys.stderr)
            ok = False
            continue
        seen.add(run + n)
    return ok


def covers(path):
    """#703: card numbers named on "Covers: #N #M" lines of plan.md ->
    ["#N", ...]. No such line: none (the run touches no other card)."""
    try:
        text = open(path, encoding="utf-8").read()
    except OSError:
        return []
    out = []
    for line in COVERS.findall(text):
        for n in re.findall(r"#(\d+)", line):
            if "#" + n not in out:
                out.append("#" + n)
    return out


def close_covered(run, d, lines, bad, seen, issues):
    """#703: after the run, tell every card the plan Covers. An ok run
    (every step passed) moves the card to Queued, back to its worker,
    with one note. A failed run or one stopped at a check only comments:
    the card stays in Pending approval. Never withdraws an open ask: a
    note refused for one (#541) is skipped, the card still moves.
    Marks (RUN+covers#N, RUN+moved#N) stop repeats. -> all done?"""
    when = f"{run[:4]}-{run[4:6]}-{run[6:8]} {run[9:11]}:{run[11:13]}"
    sk = sum(1 for l in lines if SKIP.match(l))
    good = not bad and sk == 0
    ok = True
    for n in covers(os.path.join(d, "plan.md")):
        if run + "covers" + n in seen:
            continue
        if good and run + "moved" + n not in seen and BOARD:
            r = subprocess.run([BOARD, "move", n.lstrip("#"), "Queued"],
                               capture_output=True, text=True)
            if r.returncode != 0:
                print("watch-gsu-runs: move failed:", n, r.stderr.strip(),
                      file=sys.stderr)
                ok = False
                continue
            seen.add(run + "moved" + n)
        if good:
            text = (f"gsu run {when} finished: every step passed. "
                    "Back to you.")
        elif bad:
            text = (f"gsu run {when} FAILED: {bad}. Still in Pending "
                    "approval; the fix plan follows.")
        else:
            text = (f"gsu run {when} stopped at a check: {sk} step(s) "
                    "skipped, nothing failed. Still in Pending approval.")
        if good and n in issues.split():
            seen.add(run + "covers" + n)  # post_ok already noted it
            continue
        ref = full_ref(n)  # #768: OWNER/NAME#N, never a bare #N (#761)
        if not ref:
            print("watch-gsu-runs: note failed:", n, "no board repo (REPO=)",
                  file=sys.stderr)
            ok = False
            continue
        r = run_sec("say", "--no-ask", *VOICE, ref, text)
        if r.returncode == 2 and REFUSED in r.stderr:
            print(f"watch-gsu-runs: note skipped: {n} has an open question",
                  file=sys.stderr)
        elif r.returncode == 2 and GATE_REFUSED in r.stderr:
            print("watch-gsu-runs: note skipped (gate):", n,
                  r.stderr.strip(), file=sys.stderr)
        elif r.returncode != 0:
            print("watch-gsu-runs: note failed:", n, r.stderr.strip(),
                  file=sys.stderr)
            ok = False
            continue
        seen.add(run + "covers" + n)
    return ok


def is_queue_plan(title):
    """#645: an approval-queue plan: title "Approval queue: ..." (the
    plan file name is not in the log folder, only plan.md)."""
    return title.startswith("Approval queue:")


def run_after(run, title):
    """#645: `approval-queue after RUN` once per run (state file): ok
    cards leave Pending approval without the manager. Output goes to
    stderr (the timer's log). #2023: marked done only on exit 0. A failure
    is counted ("RUN:fail" lines) and retried on the next passes; after
    AFTER_TRIES failures one secretary item is raised and it stops."""
    if not is_queue_plan(title):
        return
    done = open(AFTER_STATE).read().split() if os.path.exists(AFTER_STATE) else []
    if run in done:
        return
    try:
        p = subprocess.run([AFTER, "after", run], capture_output=True, text=True,
                           timeout=300, env={**os.environ, "SUDO_LOG_DIR": ROOT})
        out, rc = (p.stdout + p.stderr).strip(), p.returncode
    except (OSError, subprocess.TimeoutExpired) as e:
        out, rc = str(e), 1
    print(f"watch-gsu-runs: after {run} exit {rc}: {out}", file=sys.stderr)
    tries = done.count(run + ":fail") + (rc != 0)
    mark = [run + ":fail"] if rc != 0 else [run]
    if rc != 0 and tries >= AFTER_TRIES:
        r = run_sec("add-local", "alert",
                    f"gsu run {run}: approval-queue after failed {tries} times",
                    f"`approval-queue after {run}` exit {rc} {tries} times; "
                    "passed cards may still sit in Pending approval.\n"
                    f"Last output:\n{out[-1500:]}")
        if r.returncode != 0:  # not raised: keep counting, raise next pass
            print("watch-gsu-runs: queue failed:", r.stderr.strip(), file=sys.stderr)
            return
        mark = [run + ":fail", run]  # give up: no more tries
    os.makedirs(os.path.dirname(AFTER_STATE), exist_ok=True)
    with open(AFTER_STATE, "a") as f:
        f.write("\n".join(mark) + "\n")


def main():
    try:
        runs = sorted(d for d in os.listdir(ROOT) if re.fullmatch(r"\d{8}-\d{6}", d))
    except OSError:
        return 0
    seen = set(open(STATE).read().split()) if os.path.exists(STATE) else set()
    rc = 0
    for run in runs[-3:]:  # only recent runs; older ones were seen or unreadable
        d = os.path.join(ROOT, run)
        if run in seen:
            # #2023: a failed `after` is retried on later passes
            run_after(run, plan_info(os.path.join(d, "plan.md"))[0])
            continue
        try:
            lines = open(os.path.join(d, "run.log"), encoding="utf-8",
                         errors="replace").read().splitlines()
        except OSError:
            continue
        done = os.path.exists(os.path.join(d, "audit.md"))
        bad = failure(lines)
        if not bad and not done:
            try:
                age = time.time() - os.path.getmtime(os.path.join(d, "run.log"))
            except OSError:
                age = 0
            if age > STALE and not gsu_running():
                ps = prompt_step(lines)
                if ps:  # #3858
                    bad = (f"run stopped after the typed-input prompt in step "
                           f"{ps} (no step result)")
                else:
                    bad = f"no result: no audit and the log unchanged for {int(age // 60)} min (killed or closed?)"
        title, issues = plan_info(os.path.join(d, "plan.md"))
        if not bad:
            if not done:  # #430: still running: one pending step
                sec("gsu-run", run, *issues.split())
                continue
            if not post_ok(run, d, lines, seen):
                rc = 1
                continue
            if not close_covered(run, d, lines, None, seen, issues):
                rc = 1
                continue
            if not gsu_done(run, "ok", "--text", skip_text(lines), *issues.split()):
                rc = 1  # #2226: not seen, so the next pass sends it again
                continue
            run_after(run, title)
            seen.add(run)
            continue
        body = (f"A gsu run FAILED: {bad}.\nRun: {d}\nPlan: {title}\n"
                f"Issue: {issues or 'unknown: ask the user'}\n"
                "Write the next round's sudo plan (fix + check), post it on the issue "
                "and ask for a new yes. Never run it yourself.\n\nLast log lines:\n"
                + "\n".join(lines[-TAIL:]))
        if restaged(issues):  # #4781: no manager item, the queue has it
            print(f"watch-gsu-runs: {run} failed ({bad}); cards {issues} "
                  "are in the restaged plan: no gsu-fail item")
            seen.add(run + "queued")
            first = issues.split()[0]  # the approval issue: one short note
            ref = full_ref(first)
            if ref and run + "restaged" not in seen:
                r = run_sec("say", "--no-ask", *VOICE, ref,
                            f"gsu run failed ({bad}). The approval queue "
                            "already restaged the next plan for these "
                            "cards: no manager item.")
                if r.returncode == 0:
                    seen.add(run + "restaged")
                elif r.returncode != 2:  # 2 = refused (open ask/gate): skip
                    print("watch-gsu-runs: restaged note failed:", first,
                          r.stderr.strip(), file=sys.stderr)
        if run + "queued" not in seen:  # #2226: a gsu-done retry never re-queues
            r = run_sec("add-local", "gsu-fail", f"gsu run {run} failed: {bad}", body)
            if r.returncode != 0:
                print("watch-gsu-runs: queue failed:", r.stderr.strip(), file=sys.stderr)
                rc = 1
                continue
            print(r.stdout.strip())
            seen.add(run + "queued")
        close_covered(run, d, lines, bad, seen, issues)  # comment only
        if not gsu_done(run, "failed", *issues.split()):
            rc = 1
            continue
        run_after(run, title)
        seen.add(run)
    os.makedirs(os.path.dirname(STATE), exist_ok=True)
    with open(STATE + ".tmp", "w") as f:
        f.write("\n".join(sorted(seen)) + "\n")
    os.replace(STATE + ".tmp", STATE)
    return rc


if __name__ == "__main__":
    sys.exit(main())
