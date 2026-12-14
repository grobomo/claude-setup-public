#!/bin/sh
# Tests for label-issue-types.py (#366): fake gh and fake Haiku
# (injected runner), no network, no model.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
exec python3 -I - "$D" <<'EOF'
import importlib.util, json, os, sys, types
spec = importlib.util.spec_from_file_location(
    "l", os.path.join(sys.argv[1], "label-issue-types.py"))
l = importlib.util.module_from_spec(spec)
spec.loader.exec_module(l)
l.SCOPE = []  # systemd-run has its own -p
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

def iss(n, title, labels=()):
    return {"number": n, "title": title, "body": "b" * 900,
            "labels": [{"name": x} for x in labels]}

I = [iss(1, "Board crashes on load"),          # keyword bug
     iss(2, "App crashes", ["ux"]),            # typed: keep
     iss(3, "Phone layout", ["enhancement"]),  # non-type label
     iss(4, "Timer drift", ["infra", "bug"]),  # typed: keep
     iss(5, "Research: backup tools"),         # keyword research
     iss(6, "Something vague")]

def fake(answer="3 ux\n6 infra", is_error=False, gh_rc=0,
         edit_rc=0, issues=None):
    calls = []
    def go(c, **kw):
        calls.append(c)
        o = types.SimpleNamespace(returncode=0, stdout="",
                                  stderr="err")
        if "-p" in c:
            o.stdout = json.dumps({"result": answer, "is_error":
                                   is_error, "total_cost_usd": 0.01})
        elif c[1:3] == ["issue", "list"]:
            o.returncode = gh_rc
            o.stdout = json.dumps(I if issues is None else issues)
        elif c[1:3] == ["issue", "edit"]:
            o.returncode = edit_rc
        return o
    return go, calls

edits = lambda calls: [c for c in calls if c[1:3] == ["issue", "edit"]]
added = lambda calls: {int(c[3]): c[c.index("--add-label") + 1]
                       for c in edits(calls)}

go, calls = fake("2 bug\n3 ux\n4 ux\n6 infra")
check("run: rc 0", l.main(["o/r"], go) == 0)
check("labels: keyword, then haiku",
      added(calls) == {1: "bug", 3: "ux", 5: "research", 6: "infra"})
check("never overwrites: typed issues untouched, add only",
      2 not in added(calls) and 4 not in added(calls)
      and not any("--remove-label" in c for c in calls))
p = [c for c in calls if "-p" in c]
check("one haiku call, only for non-keyword issues",
      len(p) == 1 and "#3 " in p[0][p[0].index("-p") + 1]
      and "#1 " not in p[0][p[0].index("-p") + 1]
      and p[0][p[0].index("--model") + 1] == "claude-haiku-5-5"
      and p[0][p[0].index("--tools") + 1] == ""
      and "--restricted" in p[0])
check("body cut to 300 chars",
      "b" * 301 not in p[0][p[0].index("-p") + 1])

go, calls = fake("3 feature\n6 Infra.\n7 bug\n2 bug")
l.main(["o/r"], go)
check("rejects a label outside the 5; and unasked numbers",
      added(calls) == {1: "bug", 5: "research", 6: "infra"})
go, calls = fake("3 ux\n3 bug\n6 ok then: infra")
l.main(["o/r"], go)
check("ambiguous or chatty answers skipped",
      3 not in added(calls) and 6 not in added(calls))

many = [iss(n, "Plain title") for n in range(100, 180)]
go, calls = fake("", issues=many)
l.main(["o/r"], go)
p = [c for c in calls if "-p" in c][0]
check("cap: default 50 issues sent",
      p[p.index("-p") + 1].count("\n#") == 50)
go, calls = fake("\n".join(f"{n} bug" for n in range(100, 180)),
                 issues=many)
l.main(["o/r", "--max", "7"], go)
check("cap: --max 7 -> 7 edits", len(edits(calls)) == 7)

go, calls = fake()
l.main(["o/r", "--dry-run"], go)
check("dry run: no edits", edits(calls) == [])
go, calls = fake(is_error=True)
check("model error: rc 0, keyword labels still applied",
      l.main(["o/r"], go) == 0
      and added(calls) == {1: "bug", 5: "research"})
go, calls = fake(edit_rc=1)
check("edit fails: rc 0, reported", l.main(["o/r"], go) == 0)
go, calls = fake(gh_rc=1)
check("issue list fails -> 2", l.main(["o/r"], go) == 2)
go, calls = fake()
check("bad args -> 2", l.main([], go) == 2
      and l.main(["o/r", "--max"], go) == 2
      and l.main(["o/r", "--max", "x"], go) == 2)
check("keywords: word bounds",
      l.by_keyword("debug panel") is None
      and l.by_keyword("Login FAILS") == "bug"
      and l.by_keyword("Do UX review") == "ux")
sys.exit(1 if fails else 0)
EOF
