#!/usr/bin/python3 -I
"""Weekly, monthly and yearly reflection (#2230, part of #1728).

Usage: run-periodic-reflection.py weekly|monthly|yearly OWNER/REPO
                                  [--today YYYY-MM-DD] [--out DIR]
Same two stages and caps as the daily reflection (Sonnet patterns $0.6,
Opus proposals $2), same runner code (run-daily-reflection.py stage()),
same output shape, so post-daily-reflection.py posts it to the pinned issue
and files each idea as one yes|no card:
  weekly   reads the last 7 daily reflections and the friction trend
  monthly  reads the weekly findings of the month just ended; runs on day 1
  yearly   reads the monthly findings of the year just ended; runs on 1 Jan
Folders: STATE/weekly/DATE, STATE/monthly/YYYY-MM, STATE/yearly/YYYY (STATE
is the daily reflection state folder). Prints the folder on the last line
when it ran; a skip says why on stderr and prints nothing. Exit 0 ok or
skipped, 2 error. Env FRICTION_HISTORIES: history files (space separated)
for the trend; default the local file and the other local users' files.
Plan: wiki/plans/daily-reflection.md (weekly, monthly, yearly)
"""
import datetime, importlib.util, os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, f):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, f))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


RDR = _load("run_daily_reflection", "run-daily-reflection.py")
FT = _load("friction_trend", "friction_trend.py")

IDEAL = (" End proposals.md with the ideas, each as a heading '## N. TITLE'"
         " (1 to 3, best first), each with cost, benefit and a test. Before"
         " them write a section '## Ideal system': what you would build if"
         " you started fresh, and the gap from today. Pause and think about"
         " it; do not just extend what exists. The user decides each idea"
         " yes or no. Cadence changes of these reflections are allowed as"
         " ideas.")
LEVELS = {
    "weekly": ("the daily reflections of the past week (daily/) and the "
               "friction trend (friction-trend.txt)", "week"),
    "monthly": ("the weekly findings of the month just ended (weekly/)",
                "month"),
    "yearly": ("the monthly findings of the year just ended (monthly/)",
               "year"),
}


def prompts(level):
    what, unit = LEVELS[level]
    pat = ("You reflect on a " + unit + " of work by an unattended Claude "
           "Code agent. The files in the current folder are the evidence: "
           + what + ". Note the patterns that repeat across the " + unit
           + " and, where earlier ideas were tried, which of them helped. "
           "Cite every fact as (evidence 1: FILE line N). Put inferences "
           "under a line \"My reading, I think:\" (no citation). "
           "Only patterns seen at least twice. " + RDR.WIDTH)
    pro = ("You propose improvements for an unattended Claude Code agent. "
           "Read facts.md and patterns.md in the current folder. The "
           "project is at " + os.path.abspath(RDR.ROOT) + " (read-only). "
           "Grep it to check an idea does not exist already and say what "
           "you checked. No change that weakens a security boundary."
           + IDEAL + " " + RDR.WIDTH)
    return pat, pro


def due(level, today):
    """Reason string when LEVEL must not run on TODAY, else ''."""
    if level == "monthly" and today.day != 1:
        return "monthly runs on day 1 only"
    if level == "yearly" and (today.month, today.day) != (1, 1):
        return "yearly runs on 1 January only"
    return ""


def sources(level, state, today):
    """[(label, path)] of the findings files LEVEL reads."""
    out = []
    if level == "weekly":
        for back in range(1, 8):
            d = (today - datetime.timedelta(days=back)).isoformat()
            out += [(f"{d}-{n}", os.path.join(state, d, n + ".md"))
                    for n in ("patterns", "proposals")]
    elif level == "monthly":
        prev = today - datetime.timedelta(days=1)  # day 1: last day of last month
        base = os.path.join(state, "weekly")
        for d in sorted(os.listdir(base)) if os.path.isdir(base) else []:
            if d[:7] == prev.strftime("%Y-%m"):
                out += [(f"{d}-{n}", os.path.join(base, d, n + ".md"))
                        for n in ("patterns", "proposals")]
    else:
        base = os.path.join(state, "monthly")
        for d in sorted(os.listdir(base)) if os.path.isdir(base) else []:
            if d[:4] == str(today.year - 1):
                out += [(f"{d}-{n}", os.path.join(base, d, n + ".md"))
                        for n in ("patterns", "proposals")]
    return [(a, p) for a, p in out if os.path.isfile(p)]


def out_dir(level, state, today):
    prev = today - datetime.timedelta(days=1)
    name = {"weekly": today.isoformat(), "monthly": prev.strftime("%Y-%m"),
            "yearly": str(today.year - 1)}[level]
    return os.path.join(state, level, name)


def gather(level, state, out, today):
    """Copy the inputs into OUT; write facts.md. Returns the file count."""
    sub = {"weekly": "daily", "monthly": "weekly", "yearly": "monthly"}[level]
    srcs = sources(level, state, today)
    os.makedirs(os.path.join(out, sub), exist_ok=True)
    for label, p in srcs:
        shutil.copy(p, os.path.join(out, sub, label + ".md"))
    facts = ["%s reflection %s" % (level.capitalize(), os.path.basename(out)),
             "", "Findings read: %d file(s) in %s/" % (len(srcs), sub)]
    if level == "weekly":
        hist = os.environ.get("FRICTION_HISTORIES", "").split() or FT.default_paths()
        trend = FT.text(hist, today)
        RDR.write(out, "friction-trend.txt", trend + "\n")
        facts += ["", "Friction trend (blocks, last 7 days vs the 7 before):",
                  trend]
    RDR.write(out, "facts.md", "\n".join(facts) + "\n")
    return len(srcs)


def main(argv, runner=RDR.run, now=None):
    a = list(argv)
    opts = {"--today": None, "--out": None}
    for k in opts:
        if k in a:
            i = a.index(k)
            if i + 1 >= len(a):
                a = []
                break
            opts[k] = a[i + 1]
            del a[i:i + 2]
    try:
        today = datetime.date.fromisoformat(opts["--today"]) \
            if opts["--today"] else datetime.date.today()
    except ValueError:
        a = []
    if len(a) != 2 or a[0] not in LEVELS or "/" not in a[1]:
        print(next(x for x in __doc__.splitlines()
                   if x.startswith("Usage")), file=sys.stderr)
        return 2
    level = a[0]
    why = due(level, today)
    if why:
        print("skip: " + why, file=sys.stderr)
        return 0
    if os.path.exists(RDR.STOP_ALL):
        print("skip: STOP-ALL set", file=sys.stderr)
        return 0
    p = RDR.pace()
    if p.split()[:1] in (["lean"], ["triage"]):
        print(f"skip: usage pace {p} (#783)", file=sys.stderr)
        return 0
    state = RDR.STATE
    out = opts["--out"] or out_dir(level, state, today)
    if os.path.exists(os.path.join(out, "proposals.md")):
        print("skip: already done: " + out, file=sys.stderr)
        return 0
    now = now or datetime.datetime.now()
    pat_p, pro_p = prompts(level)
    try:
        if gather(level, state, out, today) == 0:
            print("skip: no findings to read", file=sys.stderr)
            return 0
        pat, c2 = RDR.stage("sonnet", pat_p, out, 25, 0.6, runner)
        RDR.write(out, "patterns.md", pat)
        pro, c3 = RDR.stage("opus", pro_p, out, 25, 2, runner)
        RDR.write(out, "proposals.md", pro)
    except (RuntimeError, OSError, RDR.subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    with open(os.path.join(os.path.dirname(os.path.abspath(out)),
                           "costs.log"), "a") as f:
        f.write(f"{os.path.basename(out)} {now:%T} sonnet {c2:.4f} "
                f"opus {c3:.4f}\n")
    print(out)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
