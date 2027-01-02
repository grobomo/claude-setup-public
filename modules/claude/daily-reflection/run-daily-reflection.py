#!/usr/bin/python3 -I
"""Daily reflection, stages 2 and 3 (#206).

Gathers the day's inputs into a work folder, then:
- stage 2 (Sonnet): recurring problems, each with evidence;
- stage 3 (Opus): 1-3 process changes with cost/benefit/test.
Both run `claude -p` with read-only tools in a memory-capped
scope, cwd = the work folder (same pattern as the receptionist
in modules/comms-app/serve-comms-app.py).

Usage: run-daily-reflection.py OWNER/REPO [--days N] [--out DIR]
Writes DIR/{facts,patterns,proposals}.md and appends the cost of
each stage to DIR/../costs.log. Posts nothing (dry run is the
only mode until the posting step is approved and built).
Skips the whole run (exit 0, says why) under STOP-ALL, and in usage
pace lean or triage (tools/usage-pace, #783, decision 0083): the
reflection is optional work, the weekly limit goes to the board first.
Exit 0 ok, 2 error.
Plan: wiki/plans/daily-reflection.md
"""
import collections, datetime, glob, importlib.util, json, os, re, shlex, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
FACTS = os.path.join(HERE, "collect-issue-facts.py")
LABEL = os.path.join(HERE, "label-issue-types.py")
SCORE = os.path.join(HERE, "score-manager.py")
ASKS = os.path.join(ROOT, "tools", "report-ask-answers")
DISP = os.path.join(ROOT, "tools", "report-l1-dispatch")
IDLE = os.path.join(ROOT, "tools", "report-no-cards-causes")
FLOW = os.path.join(ROOT, "tools", "report-card-flow")
BOARD = os.path.join(ROOT, "tools", "board")
RCA = os.path.join(ROOT, "wiki", "rca")
LESSONS = os.path.join(ROOT, "wiki", "lessons.md")
HOOKLOG = os.path.expanduser("~/.cache/claude-setup/work-hooks.log")
STATE = os.path.expanduser("~/.local/state/claude-setup/reflection")
CLAUDE = os.environ.get("CLAUDE_BIN", "claude")
# Stop all (#250): while this file exists, start no Claude.
STOP_ALL = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup"), "STOP-ALL")
# Usage pace (#783): env PACE_CMD (empty = off).
PACE = os.environ.get("PACE_CMD", os.path.join(ROOT, "tools", "usage-pace"))
SCOPE = shlex.split(os.environ.get(
    "SCOPE_CMD", "systemd-run --user --scope -q -p MemoryMax=250M"
    " -p MemorySwapMax=100M"))
WIDTH = ("Write markdown. Every line inside a code block is at most "
         "38 characters. Prose is not hard-wrapped. ASCII only.")
PATTERNS = (
    "You review one day of work by an unattended Claude Code agent."
    " The files in the current folder are the evidence: facts.md "
    "(issue counts, column times), scorecard.md (the manager's "
    "idle workers and PR/item waits), rca/ (new root-cause analyses),"
    " lessons-new.md (new lessons), stop-loops.txt (Stop-hook "
    "blocks per session), ask-answers.txt (how the user answered "
    "questions), l1-dispatch.txt (which cards L2 let workers "
    "take, refusals, errors), idle-causes.txt (why workers sat "
    "idle with no cards, minutes per cause). Stop-hook blocks are the normal nudge that keeps"
    " the agent working; stop-loops.txt lists only bursts, which "
    "may mean the agent was stuck. The project repo is at "
    + os.path.abspath(ROOT) + " (read-only for you): read the "
    "wiki/rca/README.md and the RCA files before concluding. List up to 5 recurring problems. For each: one "
    "line naming it, then the evidence (file and line, or issue "
    "#N). Only problems seen at least twice. If none, say so. "
    "Cite every fact sentence as (evidence 1: FILE line N), e.g. "
    "(evidence 1: facts.md line 3): all files are kept as one "
    "bundle, evidence 1 (#2452). Quote a kept line word for word, "
    "never reword it. Cite a wiki page line as wiki/PATH.md:N, "
    "e.g. (evidence 1: wiki/rca/NAME.md:7) (#4333). Put "
    "inferences under a line \"My reading, I think:\" (no citation). "
    + WIDTH)
PROPOSALS = (
    "You propose process changes for an unattended Claude Code "
    "agent. Read facts.md and patterns.md in the current folder. "
    "The project is at " + os.path.abspath(ROOT) + " (may not be a git "
    "repo; changes go in by pull request; wiki/ holds plans, decisions"
    " and lessons; the agent asks the user only through "
    "tools/secretary say on GitHub issues). Before proposing a change, Grep the project "
    "to check it does not exist already, and say what you "
    "checked. "
    "Propose 1 to 3 changes, best first. For each: title (one "
    "line), problem it fixes (cite patterns.md), the change, cost "
    "(time, tokens, risk), benefit, and a test that shows within "
    "a week whether it worked. No change that weakens a security "
    "boundary. " + WIDTH)


def _retro():
    """retro_inputs.py (#3936), loaded by path: -I has no sys.path."""
    spec = importlib.util.spec_from_file_location(
        "retro_inputs", os.path.join(HERE, "retro_inputs.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True,
                          stdin=subprocess.DEVNULL, **kw)


def block_reason(rest):
    """Text after "block" in a hook-log line -> the rule name:
    ": WAITING with 3 Queued card(s)" -> "WAITING with"; the
    secretary item text is cut to "secretary" (#364)."""
    r = re.split(r"\s*\(|\s*\d", rest.lstrip(": "), 1)[0].strip()
    if r.startswith("secretary"):
        return "secretary"
    return r or "(no reason)"


def stop_loops(lines, since, window=600, min_burst=5):
    """Hook-log lines -> one line per session whose Stop blocks
    since SINCE include a burst: MIN_BURST or more within WINDOW
    seconds. Single blocks are the normal keep-working nudge."""
    per = {}
    for l in lines:
        m = re.match(r"(\S+ \S+) stop: (\S+) block(.*)", l)
        if not m:
            continue
        try:
            t = datetime.datetime.strptime(m.group(1),
                                           "%Y-%m-%d %H:%M:%S")
        except ValueError:
            continue
        if t >= since:
            per.setdefault(m.group(2), []).append(
                (t, block_reason(m.group(3))))
    out = []
    for s, v in sorted(per.items()):
        v.sort()
        why = collections.Counter(r for _, r in v)
        v = [t for t, _ in v]
        j, burst = 0, 0
        for i, t in enumerate(v):
            while (t - v[j]).total_seconds() > window:
                j += 1
            burst = max(burst, i - j + 1)
        if burst >= min_burst:
            out.append(f"{s}: {len(v)} blocks {v[0]:%F %R}.."
                       f"{v[-1]:%F %R}, up to {burst} in "
                       f"{window // 60} min\n" + "\n".join(
                           f"  {r}: {n}" for r, n in
                           why.most_common()))
    return out


def new_lessons(text, old):
    """Lines of TEXT after the old snapshot OLD (None: last 60)."""
    if old is not None and text.startswith(old):
        return text[len(old):]
    return "\n".join(text.splitlines()[-60:])


def pace():
    """First line of tools/usage-pace, "" when off or failing (fail open)."""
    if not PACE:
        return ""
    try:
        r = subprocess.run([PACE], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.SubprocessError):
        return ""
    return (r.stdout.strip().splitlines() or [""])[0]


def gather(repo, days, out, now, runner=run):
    """Write the stage 2 inputs into OUT. Raises RuntimeError."""
    # #366: type labels first, so the counts below use them; a
    # failure is a line, never a stop.
    r = runner([sys.executable, "-I", LABEL, repo], timeout=600)
    write(out, "labels.txt", r.stdout if r.returncode == 0
          else "label-issue-types failed: " + r.stderr[:200])
    r = runner([sys.executable, "-I", FACTS, repo, "--days",
                str(days)], timeout=300)
    if r.returncode:
        raise RuntimeError("facts: " + r.stderr.strip()[:200])
    facts = r.stdout
    # #3260: Verify column state from the board; a failure is a line.
    b = runner([sys.executable, "-I", BOARD, "qa-stats"], timeout=120)
    facts = facts.rstrip("\n") + "\n" + (
        b.stdout.strip() if b.returncode == 0 and b.stdout.strip()
        else "Verify now: unknown (board qa-stats failed)") + "\n"
    write(out, "facts.md", facts)
    r = runner([ASKS, "--days", str(days)], timeout=300)
    write(out, "ask-answers.txt", r.stdout if r.returncode == 0
          else "report-ask-answers failed: " + r.stderr[:200])
    r = runner([DISP, "--days", str(days)], timeout=60)
    write(out, "l1-dispatch.txt", r.stdout if r.returncode == 0
          else "report-l1-dispatch failed: " + r.stderr[:200])
    # #1364: idle minutes split by cause; a failure is a line.
    r = runner([IDLE, "--hours", str(days * 24)], timeout=60)
    write(out, "idle-causes.txt", r.stdout if r.returncode == 0
          else "report-no-cards-causes failed: " + r.stderr[:200])
    # #2400: card flow (flaps, rework); a failure is a line.
    r = runner([FLOW, "--days", str(days), "--repo", repo], timeout=120)
    write(out, "card-flow.txt", r.stdout if r.returncode == 0
          else "report-card-flow failed: " + r.stderr[:200])
    # #325: the manager's own outcomes (idle workers, PR and item
    # waits); a failure is a line, never a stop.
    # #730: worker PRs live in PUBLIC_REPO, not the board repo.
    pub = os.environ.get("PUBLIC_REPO") or ""
    r = runner([sys.executable, "-I", SCORE, repo, "--hours",
                str(days * 24)] + (["--pr-repo", pub] if "/" in pub
                                   else []), timeout=120)
    write(out, "scorecard.md", r.stdout if r.returncode == 0
          else "score-manager failed: " + r.stderr[:200])
    since = now - datetime.timedelta(days=days)
    os.makedirs(os.path.join(out, "rca"), exist_ok=True)
    for f in glob.glob(os.path.join(RCA, "*.md")):
        if os.path.getmtime(f) >= since.timestamp():
            shutil.copy(f, os.path.join(out, "rca"))
    try:
        with open(HOOKLOG) as f:
            loops = stop_loops(f, since)
    except OSError:
        loops = ["(no hook log)"]
    write(out, "stop-loops.txt", "\n".join(loops) or "none")
    snap = os.path.join(STATE, "lessons-snapshot.md")
    text = open(LESSONS, encoding="utf-8").read()
    old = (open(snap, encoding="utf-8").read()
           if os.path.exists(snap) else None)
    write(out, "lessons-new.md", new_lessons(text, old) or "none")
    return lambda: write(STATE, "lessons-snapshot.md", text)


def write(d, name, text):
    os.makedirs(d, exist_ok=True)
    with open(os.path.join(d, name), "w", encoding="utf-8") as f:
        f.write(text)


def stage(model, prompt, out, turns, budget, runner=run):
    """One claude -p call; returns (result text, cost usd)."""
    cmd = SCOPE + [CLAUDE, "-p", "Do the task now.", "--restricted",
                   "--model",
                   model, "--tools", "Read,Grep,Glob",
                   "--disallowedTools", "mcp__*",
                   "--strict-mcp-config", "--add-dir",
                   os.path.abspath(ROOT), "--permission-mode",
                   "dontAsk", "--max-turns", str(turns),
                   "--max-budget-usd", str(budget),
                   "--output-format", "json",
                   "--append-system-prompt", prompt]
    r = runner(cmd, cwd=out, timeout=900)
    try:
        d = json.loads(r.stdout)
    except ValueError:
        raise RuntimeError(f"{model}: rc {r.returncode}: "
                           + r.stderr.strip()[-200:])
    if d.get("is_error") or "result" not in d:
        raise RuntimeError(f"{model}: " + str(d.get("subtype")))
    return d["result"], float(d.get("total_cost_usd") or 0)


def retro(out, now, runner=run):
    """#3936: the user's six retro questions -> out/retro.md.
    Returns the cost. A failed model call gives "no data" answers."""
    ri = _retro()
    day = (now - datetime.timedelta(days=1)).strftime("%F")
    files = ri.gather_retro(out, day, HOOKLOG)
    cost = [0.0]

    def ask(p):
        try:
            text, c = stage("sonnet", p, out, 12, 0.4, runner)
        except RuntimeError:
            return ""
        cost[0] += c
        return text
    write(out, "retro.md", ri.answer(files, ask))
    return cost[0]


def _themes():
    """user_themes.py (#4994), loaded by path."""
    spec = importlib.util.spec_from_file_location(
        "user_themes", os.path.join(HERE, "user_themes.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def themes_stage(out, now, runner=run):
    """#4994: the user-themes stage -> out/themes.md. Returns the
    cost. Any failure leaves no themes.md (optional section)."""
    ut = _themes()
    home = os.path.expanduser("~/.claude")
    mem = os.environ.get("MEMORY_DIR") or next(iter(sorted(glob.glob(
        os.path.join(home, "projects", "*", "memory")))), "")
    rules = os.environ.get("USER_CLAUDE_MD",
                           os.path.join(home, "CLAUDE.md"))
    rd = os.path.join(out, "rules")
    os.makedirs(rd, exist_ok=True)
    for src, name in ((rules, "user-CLAUDE.md"),
                      (os.path.join(ROOT, "CLAUDE.md"), "project-CLAUDE.md")):
        if os.path.exists(src):
            shutil.copy(src, os.path.join(rd, name))
    for src, name in ((mem, "memory"),
                      (os.path.join(ROOT, "modules", "claude",
                                    "work-hooks"), "hooks"),
                      (os.path.join(ROOT, "wiki", "decisions"),
                       "decisions")):
        if src and os.path.isdir(src) and not os.path.exists(
                os.path.join(rd, name)):
            shutil.copytree(src, os.path.join(rd, name))
    cost = [0.0]

    def ask(p):
        text, c = stage("sonnet", p, out, 20, 0.5, runner)
        cost[0] += c
        return text
    try:
        ut.run(out, now, ask, runner, BOARD, rules, mem, STATE,
               collector_kw={"repos": [x for x in (
                   os.environ.get("BOARD_REPO"),
                   os.environ.get("PUBLIC_REPO")) if x],
                   "login": os.environ.get("ROUTE_OWNER", "")})
    except (RuntimeError, OSError, ValueError,
            subprocess.SubprocessError) as e:
        print(f"user themes skipped: {e}", file=sys.stderr)
    return cost[0]


def main(argv, runner=run, now=None):
    args = list(argv)
    opts = {"--days": "1", "--out": None}
    for k in opts:
        if k in args:
            i = args.index(k)
            if i + 1 >= len(args):
                args = []
                break
            opts[k] = args[i + 1]
            del args[i:i + 2]
    if len(args) != 1 or "/" not in args[0] \
            or not opts["--days"].isdigit():
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    if os.path.exists(STOP_ALL):
        print(f"STOP-ALL set ({STOP_ALL}); skipping")
        return 0
    p = pace()
    if p.split()[:1] in (["lean"], ["triage"]):
        print(f"usage pace {p}; skipping the model run (#783)")
        return 0
    now = now or datetime.datetime.now()
    out = opts["--out"] or os.path.join(STATE, now.strftime("%F"))
    try:
        commit = gather(args[0], int(opts["--days"]), out, now,
                        runner)
        # Caps 0.6 + 0.4 (+ themes, #4994) keep the Sonnet column inside its $1 cap
        # (tools/report-reflection-cost).
        pat, c2 = stage("sonnet", PATTERNS, out, 25, 0.6, runner)
        write(out, "patterns.md", pat)
        c2 += retro(out, now, runner)
        c2 += themes_stage(out, now, runner)
        pro, c3 = stage("opus", PROPOSALS, out, 25, 2, runner)
        write(out, "proposals.md", pro)
    except (RuntimeError, OSError, subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    commit()
    with open(os.path.join(os.path.dirname(os.path.abspath(out)),
                           "costs.log"), "a") as f:
        f.write(f"{now:%F %T} sonnet {c2:.4f} opus {c3:.4f}\n")
    print(f"{out}: sonnet ${c2:.2f}, opus ${c3:.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
