#!/usr/bin/python3 -I
"""Weekly RCA review (#524, part of #224).

Gives every wiki/rca/*.md page to `claude -p` (read-only tools,
same sandbox wrapper as daily-reflection) and asks it to group
the pages by cause class, as JSON. Plain code then decides:
a class with THRESHOLD (2) or more distinct RCA pages becomes one
Queued card "process change: CLASS" linking the pages, unless an
open card with that title exists or every page of the class was
already proposed in an earlier run. It writes a weekly summary
(and posts it to REVIEW_ISSUE=OWNER/NAME#N if that is set).
It never edits files in the repo.

Master log (#2923, part of #1728): a card made writes rca.opened (level
1); a process-change card open more than DEADLINE_DAYS (14, first seen
open is kept in opened.json) writes rca.overdue (level 2); part cards.
Best effort: a failing tools/master-log changes nothing (env
MASTER_LOG_CMD replaces it, tests).

Usage: review-rcas.py [--out DIR]
Exit 0 ok, 2 error. Plan: wiki/plans/health-checks.md
"""
import datetime, glob, importlib.util, json, os, re, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..", "..")
RCA = os.path.join(ROOT, "wiki", "rca")
sys.path.insert(0, os.path.join(ROOT, "tools"))
from atomic_write import write_atomic  # noqa: E402  (#1102)
BOARD = os.path.join(ROOT, "tools", "board")
SECRETARY = os.path.join(ROOT, "tools", "secretary")
STATE = os.path.expanduser("~/.local/state/claude-setup/review-rcas")
THRESHOLD = 2
DEADLINE_DAYS = 14  # a process-change card open longer is overdue (#2923)
OPEN = ["Now", "Queued", "Waiting on user", "Pending approval",
        "Verify", "Parked"]
STOP_ALL = os.path.join(os.environ.get("STATE_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup"), "STOP-ALL")

# Reuse the sandboxed claude -p wrapper (stage) of daily-reflection.
_spec = importlib.util.spec_from_file_location(
    "reflection", os.path.join(HERE, "..", "..", "claude",
                               "daily-reflection",
                               "run-daily-reflection.py"))
reflection = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(reflection)

PROMPT = (
    "You group root cause analyses (RCAs) by cause class. The "
    "pages are the files in rca/ in the current folder (read "
    "rca/README.md for the format; read each page's cause chain "
    "and prevention). A cause class is a general kind of cause, "
    "for example \"missing test\", \"no alarm\", \"race\", "
    "\"empty value not checked\". Put a page in the class that "
    "best names its root cause. Answer with ONLY a JSON object, "
    "no other text: {\"classes\": [{\"name\": \"short lowercase "
    "class name\", \"rcas\": [\"0005-ship-push-race.md\", ...]}]}"
    ". Use the exact file names. Every page is in one class.")


def master_log(kind, level, subject, msg):
    """#2923: one master-log line (part cards), best effort: any
    failure is swallowed so the review never breaks. Env
    MASTER_LOG_CMD replaces tools/master-log (tests)."""
    cmd = os.environ.get("MASTER_LOG_CMD") or os.path.join(
        ROOT, "tools", "master-log")
    try:
        subprocess.run([cmd, "add", "cards", kind, str(level), subject,
                        msg[:200]], stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, timeout=20)
    except Exception:  # noqa: BLE001 -- logging is best effort
        pass


def track_open(open_names, now, path=None):
    """Remember when each process-change card was first seen open
    (opened.json: class -> epoch). Returns {class: age in days} for
    cards in OPEN_NAMES; forgets closed ones. Best effort: a bad or
    unwritable file gives {} (no overdue line), never an error."""
    path = path or os.path.join(STATE, "opened.json")
    t = now.timestamp()
    try:
        try:
            seen = json.load(open(path))
        except (OSError, ValueError):
            seen = {}
        if not isinstance(seen, dict):
            seen = {}
        seen = {k: v for k, v in seen.items()
                if k in open_names and isinstance(v, (int, float))}
        for k in open_names:
            seen.setdefault(k, t)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        write_atomic(path, json.dumps(seen))
        return {k: (t - v) / 86400 for k, v in seen.items()}
    except (OSError, ValueError, TypeError):
        return {}


def run(cmd, **kw):
    kw.setdefault("timeout", 120)  # #1824: a caller's timeout wins
    return subprocess.run(cmd, capture_output=True, text=True,
                          stdin=subprocess.DEVNULL, **kw)


def parse_classes(text, pages):
    """Model text -> {class name: sorted distinct page names that
    exist in PAGES}. Raises ValueError on a bad shape."""
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        raise ValueError("no JSON in the answer")
    d = json.loads(m.group(0))
    out = {}
    for c in d["classes"]:
        name = re.sub(r"\s+", " ", str(c["name"]).strip().lower())[:60]
        got = {p for p in c["rcas"] if p in pages}
        if name and got:
            out.setdefault(name, set()).update(got)
    return {k: sorted(v) for k, v in out.items()}


def repeated(classes, threshold=THRESHOLD):
    return {k: v for k, v in classes.items() if len(v) >= threshold}


def open_titles(runner):
    r = runner([BOARD, "list"] + OPEN)
    if r.returncode:
        raise RuntimeError("board list: " + r.stderr.strip()[-200:])
    return [re.sub(r"^#\d+ \[[^\]]*\] ", "", l) for l in
            r.stdout.splitlines()]


def main(argv, runner=run, now=None):
    args = list(argv)
    out = None
    if "--out" in args:
        i = args.index("--out")
        if i + 1 >= len(args):
            print(__doc__.splitlines()[-3], file=sys.stderr)
            return 2
        out = args[i + 1]
        del args[i:i + 2]
    if args:
        print(__doc__.splitlines()[-3], file=sys.stderr)
        return 2
    if os.path.exists(STOP_ALL):
        print(f"STOP-ALL set ({STOP_ALL}); skipping")
        return 0
    now = now or datetime.datetime.now()
    out = out or os.path.join(STATE, now.strftime("%F"))
    try:
        files = sorted(f for f in glob.glob(os.path.join(RCA, "*.md"))
                       if os.path.basename(f) != "README.md")
        pages = {os.path.basename(f) for f in files}
        if not pages:
            raise RuntimeError("no RCA pages in " + RCA)
        os.makedirs(os.path.join(out, "rca"), exist_ok=True)
        for f in files + [os.path.join(RCA, "README.md")]:
            if os.path.exists(f):
                shutil.copy(f, os.path.join(out, "rca"))
        text, cost = reflection.stage("sonnet", PROMPT, out, 25, 1,
                                      runner)
        classes = parse_classes(text, pages)
        seen_path = os.path.join(STATE, "proposed.json")
        try:
            seen = json.load(open(seen_path))
        except (OSError, ValueError):
            seen = {}
        done_pages = {p for v in seen.values() for p in v}
        titles = open_titles(runner)
        env = dict(os.environ, BOARD_AS="L4 review-rcas")
        lines = []
        # #2923: age of the process-change cards still open
        open_names = {t[len("process change: "):] for t in titles
                      if t.startswith("process change: ")}
        ages = track_open(open_names, now)
        for name, rcas in sorted(repeated(classes).items()):
            title = f"process change: {name}"
            if title in titles:
                lines.append(f"- {name}: {len(rcas)} RCAs, card open")
                if ages.get(name, 0) > DEADLINE_DAYS:
                    master_log("rca.overdue", 2, name,
                               f"process change card \"{name}\" open "
                               f"{ages[name]:.0f} days (deadline "
                               f"{DEADLINE_DAYS})")
            elif set(rcas) <= done_pages:
                lines.append(f"- {name}: {len(rcas)} RCAs, already "
                             "proposed earlier")
            else:
                body = ("The weekly RCA review (#524) found "
                        f"{len(rcas)} RCAs with the same cause class "
                        f"\"{name}\":\n\n" + "\n".join(
                            f"- wiki/rca/{p}" for p in rcas) +
                        "\n\nFind what the pages share and propose one"
                        " process change (test, alarm or rule) that "
                        "stops the class.\n")
                r = runner([BOARD, "add", "Queued", title[:120], body],
                           env=env)
                tw = re.search(r"#(\d+) looks like a twin",
                               (r.stderr or "") + (r.stdout or ""))
                if r.returncode and tw:
                    # #1824: the twin check is right; skip, go on.
                    print(f"skipped: twin of #{tw.group(1)} ({name})")
                    lines.append(f"- {name}: {len(rcas)} RCAs, skipped: "
                                 f"twin of #{tw.group(1)}")
                    continue
                if r.returncode:
                    raise RuntimeError("board add: "
                                       + r.stderr.strip()[-200:])
                master_log("rca.opened", 1, name,
                           f"process change card \"{name}\" opened for "
                           f"{len(rcas)} RCAs")
                track_open(open_names | {name}, now)
                seen[name] = rcas
                os.makedirs(STATE, exist_ok=True)
                write_atomic(seen_path, json.dumps(seen))
                lines.append(f"- {name}: {len(rcas)} RCAs, card made")
        single = len(classes) - len(repeated(classes))
        summary = (f"# Weekly RCA review {now:%F}\n\n{len(pages)} RCA "
                   f"pages, {len(classes)} cause classes.\n\n"
                   + ("\n".join(lines) or "No class seen "
                      f"{THRESHOLD}+ times.")
                   + f"\n\n{single} class(es) seen once.\n"
                   f"Cost: sonnet ${cost:.2f}\n")
        with open(os.path.join(out, "summary.md"), "w") as f:  # plain-write: one-shot report
            f.write(summary)
        os.makedirs(STATE, exist_ok=True)
        with open(os.path.join(STATE, "costs.log"), "a") as f:
            f.write(f"{now:%F %T} review-rcas sonnet {cost:.4f}\n")
        issue = os.environ.get("REVIEW_ISSUE", "")
        if issue:
            r = runner([SECRETARY, "say", issue, "-F",
                        os.path.join(out, "summary.md")])
            if r.returncode:
                raise RuntimeError("say: " + r.stderr.strip()[-200:])
    except (RuntimeError, ValueError, KeyError, TypeError, OSError,
            subprocess.SubprocessError) as e:
        print(f"error: {e}", file=sys.stderr)
        return 2
    print(summary)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
