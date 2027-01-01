#!/usr/bin/env python3
"""User corrections need an RCA (#4370, part of #1728, decision NNNN).

Library + CLI. Rows live in STATE_DIR/user-corrections.jsonl:
{t (epoch), when ("YYYY-MM-DD HH:MM CST"), source, text, target, card}.
A case is closed when a wiki/rca page (working tree of PROJECT_DIR, plus
origin/main and open-PR branches via git when RCA_REFS is unset) has a
line "Correction: WHEN" and, on that line or a "Prevents:" line, at least
one dl- key or #N. An open delegate row (#4756) whose text has a line exactly
'Correction: WHEN' also covers the case. Env (tests): STATE_DIR, PROJECT_DIR, RCA_REFS (empty =
working tree only).
CLI: --facts (one summary line, none when no open case),
     --open [MIN] (JSON list of open cases older than MIN minutes).
Not the alarm-agent corrections.jsonl: a different file on purpose.
"""
import json, os, re, subprocess, sys, time

ST = os.environ.get("STATE_DIR") or os.path.expanduser("~/.local/state/claude-setup")
HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.environ.get("PROJECT_DIR") or os.path.abspath(os.path.join(HERE, "..", "..", ".."))
FILE = "user-corrections.jsonl"
KEY = re.compile(r"\bdl-[0-9a-f]{6,}\b|#\d+\b")
# The user says the manager or a worker did the wrong thing / not what was asked.
WRONG = re.compile(
    r"\b(that|this|it)('?s| is|s) (wrong|not (right|what i))|"
    r"not what i (asked|wanted|said|meant)|i (already )?(told|asked|said)( you)?\b|"
    r"you (were|are) wrong|you (should ?n'?t|should not|shouldnt|didn'?t|did not|keep|forgot)|"
    r"why (did|are|do) you|stop (doing|reviewing|asking|pushing)|"
    r"(don'?t|dont|never) (do|review|ask|push|touch)|wrong (thing|way|approach)|"
    r"(need|have) to fix your|"
    r"you'?(ll| will) (forget|lose|miss)|"
    r"(the |a )?(worker|manager|claude\d?)s? (did|is|are|was|keeps?|should)", re.I)
ADDRESS = re.compile(r"\b(you|your|manager|worker|workers|claude\d?)\b", re.I)


def is_correction(text):
    return bool(text and WRONG.search(text) and ADDRESS.search(text))


def target_of(text):
    return "worker" if re.search(r"\bworkers?\b|\bclaude[1-9]\b", text, re.I) else "manager"


def record(text, when, card, source="direct-chat"):
    row = {"t": int(time.time()), "when": when, "source": source,
           "text": text, "target": target_of(text), "card": card}
    os.makedirs(ST, exist_ok=True)
    with open(os.path.join(ST, FILE), "a", encoding="utf-8") as f:
        f.write(json.dumps(row) + "\n")


def rows():
    out = []
    try:
        with open(os.path.join(ST, FILE), encoding="utf-8", errors="replace") as f:
            for l in f:
                try:
                    r = json.loads(l)
                    if isinstance(r, dict) and r.get("when"):
                        out.append(r)
                except ValueError:
                    pass
    except OSError:
        pass
    return out


def closes(page, when):
    """True when the page has 'Correction: WHEN' and a key on that line
    or on a 'Prevents:' line."""
    if ("Correction: " + when) not in page:
        return False
    for l in page.splitlines():
        if ("Correction: " + when in l or l.lstrip().startswith("Prevents:")) and KEY.search(
                l.replace("Correction: " + when, "")):
            return True
    return False


def pages(when):
    """Yield text of rca pages that mention the correction time."""
    d = os.path.join(PROJ, "wiki", "rca")
    try:
        for n in sorted(os.listdir(d)):
            if n.endswith(".md"):
                with open(os.path.join(d, n), encoding="utf-8", errors="replace") as f:
                    yield f.read()
    except OSError:
        pass
    refs = os.environ.get("RCA_REFS")
    if refs is None:
        try:
            r = subprocess.run(["git", "-C", PROJ, "for-each-ref", "--format=%(refname)",
                                "refs/remotes/origin/"], capture_output=True, text=True, timeout=10)
            refs = " ".join(x for x in r.stdout.split() if not x.endswith("/HEAD"))
        except (OSError, subprocess.SubprocessError):
            refs = ""
    for ref in refs.split()[:300]:
        try:
            g = subprocess.run(["git", "-C", PROJ, "grep", "-l", "-F", "Correction: " + when,
                                ref, "--", "wiki/rca"], capture_output=True, text=True, timeout=10)
            for line in g.stdout.splitlines()[:5]:
                s = subprocess.run(["git", "-C", PROJ, "show", line], capture_output=True,
                                   text=True, timeout=10)
                yield s.stdout
        except (OSError, subprocess.SubprocessError):
            pass


def delegate_covers(when):
    """#4756: True when an open delegate row (STATE_DIR/delegate.jsonl, not
    marked done) has a line that is exactly 'Correction: WHEN', so the manager
    is not held while a worker publishes the RCA page."""
    want = "Correction: " + when
    allr = []
    try:
        with open(os.path.join(ST, "delegate.jsonl"), encoding="utf-8", errors="replace") as f:
            for l in f:
                try:
                    r = json.loads(l)
                except ValueError:
                    continue
                if isinstance(r, dict):
                    allr.append(r)
    except OSError:
        return False
    done = {r.get("key") for r in allr if r.get("done")}
    return any(not r.get("done") and r.get("key") not in done
               and want in [x.strip() for x in str(r.get("text") or "").splitlines()]
               for r in allr)


def open_cases(min_age=0):
    now = time.time()
    out = []
    for r in rows():
        age = int((now - float(r.get("t") or now)) // 60)
        if age < min_age:
            continue
        if delegate_covers(r["when"]) or any(closes(p, r["when"]) for p in pages(r["when"])):
            continue
        out.append(dict(r, age=age))
    return out


def facts():
    c = open_cases()
    if not c:
        return ""
    old = max(x["age"] for x in c)
    lst = "; ".join("%s: %s" % (x["when"], " ".join(str(x.get("text", "")).split())[:60]) for x in c[:5])
    return "Corrections without RCA: %d (oldest %d min): %s" % (len(c), old, lst)


if __name__ == "__main__":
    try:
        if "--facts" in sys.argv:
            print(facts())
        elif "--open" in sys.argv:
            i = sys.argv.index("--open")
            m = int(sys.argv[i + 1]) if len(sys.argv) > i + 1 else 0
            print(json.dumps(open_cases(m)))
    except Exception:
        pass
    sys.exit(0)
