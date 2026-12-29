"""Retro inputs and answers for the daily reflection (#3936).

The user's six retro questions, word for word, answered each day.
gather_retro() writes three files into the day folder (no model):
  jobs.txt          per scheduled job: runs and outcome counts
  secretary-day.txt secretary items of the day by kind and how they
                    closed, longest waits (from secretary.db)
  friction.txt      hook refusals by rule
An empty source gives a line starting "no data". answer() asks one
model call only about the questions that have data; the others get
"no data" in code, never a guess. Every fact must cite a file line.
"""
import collections, datetime, json, os, re, sqlite3, subprocess

STATE = os.environ.get("STATE_DIR") or os.path.expanduser(
    "~/.local/state/claude-setup")
QUESTIONS = (
    "which scheduled tasks were the most and the least useful or "
    "productive to help build the system",
    "the same for unscheduled tasks, things the user asked or the "
    "secretary handed over",
    "what felt frustrating today, anything stuck or that you wish you "
    "did not have to do",
    "any changes you would make",
    "what are you grateful for today",
    "what are you proud of today",
)
# job name -> log file (under STATE) with "YYYY-MM-DD HH:MM:SS text"
# lines; every line counts as a run step, WARN/fail/error as a failure.
LOGS = {"deploy-main": "deploy-main.log"}
# job name -> systemd user unit; these two log to the journal only.
UNITS = {"merge-sweep": "claude-merge-sweep.service",
         "planner": "planner-run-run.service"}
BAD = re.compile(r"\b(WARN|fail\w*|error\w*|refus\w*)\b", re.I)
NO = "no data"


def journal_text(unit, day):
    """Journal lines of a user UNIT for DAY (local), "" if none."""
    nxt = (datetime.date.fromisoformat(day)
           + datetime.timedelta(days=1)).isoformat()
    try:
        r = subprocess.run(
            ["journalctl", "--user", "-u", unit, "--since", day,
             "--until", nxt, "--no-pager", "-q", "-o", "cat"],
            capture_output=True, text=True, errors="replace", timeout=60)
    except (OSError, subprocess.SubprocessError):
        return ""
    return r.stdout if r.returncode == 0 else ""


def local_day(t):
    """Local YYYY-MM-DD of an epoch number or a text time, else ''."""
    if isinstance(t, (int, float)) and not isinstance(t, bool):
        try:
            return datetime.date.fromtimestamp(t).isoformat()
        except (OverflowError, OSError, ValueError):
            return ""
    return str(t or "")[:10]


def jobs_lines(state, day):
    out = []
    for job, name in sorted(LOGS.items()):
        try:
            lines = [l for l in open(os.path.join(state, name),
                     errors="replace") if l.startswith(day)]
        except OSError:
            continue
        if lines:
            bad = sum(1 for l in lines if BAD.search(l))
            out.append(f"{job}: {len(lines)} log lines, {bad} "
                       f"failure lines ({name})")
    for job, unit in sorted(UNITS.items()):
        lines = [l for l in journal_text(unit, day).splitlines()
                 if l.strip()]
        if lines:
            bad = sum(1 for l in lines if BAD.search(l))
            out.append(f"{job}: {len(lines)} journal lines, {bad} "
                       f"failure lines ({unit})")
    n = collections.Counter()  # watchdog: JSON lines, time = epoch seconds
    try:
        for l in open(os.path.join(state, "watchdog.log"),
                      errors="replace"):
            try:
                e = json.loads(l)
            except ValueError:
                continue
            if isinstance(e, dict) and local_day(
                    e.get("time", e.get("ts"))) == day \
                    and e.get("event", "seen") == "seen":
                n[str(e.get("key", "?"))] += 1
    except OSError:
        pass
    if n:
        out.append("watchdog: " + ", ".join(
            f"{k} {v}" for k, v in n.most_common(5))
            + " alarms (watchdog.log)")
    return out or [NO + ": no scheduled job log has a line for " + day]


def secretary_lines(db, day):
    try:
        c = sqlite3.connect("file:" + db + "?mode=ro", uri=True)
        rows = c.execute(
            "SELECT kind, status, created, closed_at, note FROM items "
            "WHERE created LIKE ?", (day + "%",)).fetchall()
    except sqlite3.Error:
        return [NO + ": secretary.db unreadable or missing"]
    if not rows:
        return [NO + ": no secretary item created on " + day]
    n = collections.Counter((r[0], r[1]) for r in rows)
    out = [f"{k} / {s}: {v} items" for (k, s), v in sorted(n.items())]
    notes = collections.Counter(
        (r[4] or "").split(":")[0][:40] for r in rows if r[4])
    out += [f"closing note '{k}': {v}" for k, v in notes.most_common(5)]
    waits = []
    for _k, _s, a, b, _n in rows:
        try:
            f = "%Y-%m-%dT%H:%M:%SZ"
            waits.append((datetime.datetime.strptime(b, f)
                          - datetime.datetime.strptime(a, f)
                          ).total_seconds() / 60)
        except (TypeError, ValueError):
            pass
    if waits:
        out.append("longest item wait: %d min" % max(waits))
    return out


def friction_lines(hooklog, day):
    try:
        lines = [l for l in open(hooklog, errors="replace")
                 if l.startswith(day)]
    except OSError:
        return [NO + ": no hook log"]
    c = collections.Counter()
    for l in lines:
        m = re.match(r"\S+ \S+ (\S+): (\S+) (block|refuse\w*|deny)(.*)",
                     l)
        if m:
            c[f"{m.group(1)} {m.group(3)} {m.group(4).strip(': ')[:40]}"] += 1
    if not c:
        return [NO + ": no hook refusal on " + day]
    return [f"{k}: {v}" for k, v in c.most_common(8)]


def gather_retro(out, day, hooklog, state=STATE):
    files = {"jobs.txt": jobs_lines(state, day),
             "secretary-day.txt": secretary_lines(
                 os.path.join(state, "secretary.db"), day),
             "friction.txt": friction_lines(hooklog, day)}
    for n, ls in files.items():
        with open(os.path.join(out, n), "w", encoding="utf-8") as f:  # plain-write: one-shot day input, rewritten each run
            f.write("\n".join(ls) + "\n")
    return files


def has_data(lines):
    return bool(lines) and not lines[0].startswith(NO)


def prompt(open_q):
    qs = "\n".join(f"## {i + 1}. {QUESTIONS[i]}" for i in open_q)
    return (
        "You answer the user's retro questions about one day of an "
        "unattended Claude Code agent. Evidence files in the current "
        "folder: jobs.txt, secretary-day.txt, friction.txt, "
        "facts.md, patterns.md, and worker-exit-survey.txt if it "
        "exists. Answer ONLY these questions, each under its own "
        "heading exactly as written:\n" + qs + "\nCite every fact "
        "as (evidence N: FILE line M). A fact with no file line may "
        "not be stated: write \"no data\" for that question "
        "instead. Opinions go after a line \"My reading, I think:\" "
        "(no citation). Short. ASCII only.")


def split_answers(text):
    return {int(m.group(1)): m.group(2).strip() for m in re.finditer(
        r"^## (\d)\.[^\n]*\n(.*?)(?=^## \d\.|\Z)", text, re.M | re.S)}


def answer(files, ask):
    """FILES from gather_retro; ASK(prompt) -> model text. Returns
    the retro.md text: the six questions, answered or "no data"."""
    ok = [has_data(files["jobs.txt"]), has_data(files["secretary-day.txt"]),
          has_data(files["friction.txt"])]
    ok += [any(ok)] * 3  # questions 4 to 6 need some evidence
    open_q = [i for i, v in enumerate(ok) if v]
    got = split_answers(ask(prompt(open_q))) if open_q else {}
    parts = ["# Retro questions"]
    for i, q in enumerate(QUESTIONS):
        a = got.get(i + 1) if i in open_q else None
        parts.append(f"## {i + 1}. {q}\n\n{a or NO}")
    return "\n\n".join(parts) + "\n"
