#!/bin/sh
# Tests for tools/audit-manager-day (#1156): fake gh, git and
# claude; no network, no model.
set -eu
D=$(cd "$(dirname "$0")/../../../.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
python3 -I - "$D" "$T" <<'PY'
import datetime, importlib.machinery, importlib.util, json, os, sys
d, t = sys.argv[1], sys.argv[2]
os.environ["STATE_DIR"] = os.path.join(t, "state")
os.environ["BOARD_CONFIG"] = os.path.join(t, "board.env")
os.environ["AUDITOR_CONFIG"] = os.path.join(t, "none.env")
os.environ["AUDITOR_GLOBAL_MD"] = os.path.join(t, "g.md")
os.environ["SCOPE_CMD"] = ""
open(os.path.join(t, "g.md"), "w").write("global rules\n")
open(os.environ["BOARD_CONFIG"], "w").write(
    "REPO=OWNER/BOARD\nPUBLIC_REPO=OWNER/PUB\n")
mem = os.path.join(t, "mem"); os.makedirs(mem)
open(os.path.join(mem, "MEMORY.md"), "w").write("- [a](a.md)\n")
open(os.path.join(mem, "a.md"), "w").write("memory a\n")
os.environ["AUDITOR_MEMORY"] = mem
os.environ["MANAGER_LOGIN"] = "boss"
p = os.path.join(d, "tools", "audit-manager-day")
spec = importlib.util.spec_from_loader(
    "a", importlib.machinery.SourceFileLoader("a", p))
a = importlib.util.module_from_spec(spec)
spec.loader.exec_module(a)
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

class R:
    def __init__(s, out, rc=0):
        s.stdout, s.stderr, s.returncode = out, "", rc

PRS = [{"number": 900, "title": "Add X", "author": {"login": "claude3"},
        "mergedBy": {"login": "boss"}, "url": "https://x/pull/900",
        "reviews": [{"state": "APPROVED", "author": {"login": "boss"},
                     "body": "looks fine"}]}]
COM = [{"user": {"login": "boss"}, "body": "Decided: use ntfy",
        "issue_url": "https://api/issues/77",
        "html_url": "https://x/issues/77#c1"},
       {"user": {"login": "other"}, "body": "NOT-MANAGER",
        "issue_url": "https://api/issues/78", "html_url": "h"}]
EV = [{"actor": {"login": "boss"}, "event": "labeled",
       "label": {"name": "worker-ok"}, "issue": {"number": 81},
       "created_at": "2026-12-17T10:00:00Z"},
      {"actor": {"login": "boss"}, "event": "closed",
       "issue": {"number": 82}, "created_at": "2026-12-01T10:00:00Z"}]
GITLOG = "commit abc123 #1 ADR\n\nwiki/decisions/0106-x.md\n"
calls = []

def fake(cmd, **kw):
    calls.append((cmd, kw))
    if cmd[0] == a.GH and cmd[1] == "pr":
        return R(json.dumps(PRS))
    if cmd[0] == a.GH and "comments" in cmd[-1]:
        return R(json.dumps([COM[:1], COM[1:]]))
    if cmd[0] == a.GH and "events" in cmd[-1]:
        return R(json.dumps(EV))
    if cmd[0] == a.GIT:
        return R(GITLOG)
    if cmd[0] == a.CLAUDE:
        return R(json.dumps({"result": "Here you go:\n"
            "- Rule 5 concise -> #77 -> shorten\n"
            "- plan skipped -> #900 -> write plan first\n"}))
    return R("", 1)

now = datetime.datetime(2026, 12, 17, 23, 30,
                        tzinfo=datetime.timezone.utc)
out = os.path.join(t, "out")
rc = a.main(["--out", out, "--date", "2026-12-17"], fake, now)
check("run exits 0", rc == 0)
inp = open(os.path.join(out, "work-2026-12-17", "input.md")).read()
for want in ("#900 Add X", "review APPROVED by boss: looks fine",
             "#77 https://x/issues/77#c1: Decided: use ntfy",
             "#81 labeled worker-ok", "wiki/decisions/0106-x.md",
             "since 2026-12-16T23:30:00Z"):
    check("input has " + want, want in inp)
check("other login filtered", "NOT-MANAGER" not in inp)
check("old event filtered", "#82" not in inp)
rules = os.path.join(out, "work-2026-12-17", "rules")
check("rules copied", sorted(os.listdir(rules)) ==
      ["global-CLAUDE.md", "memory", "project-CLAUDE.md"]
      and os.path.isfile(os.path.join(rules, "memory", "a.md")))
cc = [c for c in calls if c[0][0] == a.CLAUDE][0]
check("claude runs in the work folder",
      cc[1].get("cwd") == os.path.join(out, "work-2026-12-17"))
check("prompt names input.md", "input.md" in cc[0][-1])
check("model default sonnet", cc[0][cc[0].index("--model") + 1]
      == "sonnet")
check("turn limit set", cc[0][cc[0].index("--max-turns") + 1] == "30")
got = open(os.path.join(out, "2026-12-17.md")).read()
check("exact file text", got ==
      "# Auditor 2026-12-17\n\nWindow: last 24 h, manager boss\n\n"
      "- Rule 5 concise -> #77 -> shorten\n"
      "- plan skipped -> #900 -> write plan first\n")

# Read-only: the tool list has no write tool.
WRITE = ("Edit", "Write", "NotebookEdit", "MultiEdit")
cmd = cc[0]
allowed = cmd[cmd.index("--allowedTools") + 1].split(",")
tools = cmd[cmd.index("--tools") + 1].split(",")
check("no write tool allowed",
      not any(x.split("(")[0] in WRITE for x in allowed + tools))
check("bash only read-only gh views", all(
      x in ("Read", "Grep", "Glob") or x in
      ("Bash(gh issue view:*)", "Bash(gh pr view:*)") for x in allowed))
den = cmd[cmd.index("--disallowedTools") + 1].split(",")
check("write tools denied", all(w in den for w in WRITE[:3]))
check("dontAsk mode", cmd[cmd.index("--permission-mode") + 1]
      == "dontAsk")
check("no add-dir to ~/.claude", not any(
      ".claude" in x for x in cmd if x.startswith("/")))

# Over 10 findings: capped. Free text: "No findings".
check("cap 10", a.clean("\n".join("- r%d -> #1 -> f" % i
      for i in range(15))).count("\n") == 9)
check("no findings", a.clean("All good, nothing to report.")
      == "No findings")

# Digest section.
check("digest section", a.digest_section(out, "2026-12-17") ==
      "## Auditor\n\n- Rule 5 concise -> #77 -> shorten\n"
      "- plan skipped -> #900 -> write plan first")
check("missing day file", a.digest_section(out, "2026-12-18")
      == "Auditor: did not run today")

# A failing source is listed, not hidden.
def broken(cmd, **kw):
    if cmd[0] == a.GH and cmd[1] == "pr":
        return R("", 1)
    return fake(cmd, **kw)
a.main(["--out", out, "--date", "2026-12-19"], broken, now)
inp = open(os.path.join(out, "work-2026-12-19", "input.md")).read()
check("failed source listed", "could not read: gh pr list" in inp)

# Claude error: exit 2, no day file.
def bad(cmd, **kw):
    if cmd[0] == a.CLAUDE:
        return R('{"is_error": true, "subtype": "error_max_turns"}')
    return fake(cmd, **kw)
check("claude error exit 2", a.main(
      ["--out", out, "--date", "2026-12-20"], bad, now) == 2
      and not os.path.exists(os.path.join(out, "2026-12-20.md")))

# STOP-ALL: skip, no claude.
os.makedirs(os.environ["STATE_DIR"], exist_ok=True)
a.STATE_DIR = os.environ["STATE_DIR"]
open(os.path.join(a.STATE_DIR, "STOP-ALL"), "w").close()
calls.clear()
check("STOP-ALL skips", a.main(["--out", out], fake, now) == 0
      and not calls)
sys.exit(1 if fails else 0)
PY
# Timer: 17:30 Chicago, catches up missed runs.
M=$D/modules/claude/audit-manager-day
grep -qx 'OnCalendar=\*-\*-\* 17:30:00 America/Chicago' \
  "$M/audit-manager-day.timer" && echo "ok   timer 17:30 CT" || {
  echo "FAIL timer 17:30 CT"; exit 1; }
grep -qx 'Persistent=true' "$M/audit-manager-day.timer" &&
  echo "ok   timer persistent" || { echo "FAIL persistent"; exit 1; }
