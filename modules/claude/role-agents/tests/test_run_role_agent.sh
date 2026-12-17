#!/bin/sh
# Tests for run-role-agent.py (#984): fake CLAUDE_BIN, no model.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/fake" <<'PY'
#!/usr/bin/python3
import json, os, sys
open(os.environ["FAKE_LOG"], "w").write(
    json.dumps({"argv": sys.argv[1:], "stdin": sys.stdin.read()}))
res = open(os.environ["FAKE_OUT"]).read()
if os.environ.get("FAKE_ERR"):
    print(json.dumps({"is_error": True, "subtype": "error_max_turns"}))
else:
    print(json.dumps({"result": res, "total_cost_usd": 0.01}))
PY
chmod +x "$T/fake"
exec python3 -I - "$D" "$T" <<'EOF'
import io, json, os, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

env = dict(os.environ, CLAUDE_BIN=t + "/fake", SCOPE_CMD="",
           STATE_DIR=t + "/state", FAKE_LOG=t + "/log",
           FAKE_OUT=t + "/out")

def run(answer, *extra, stdin="input text", **kw):
    open(t + "/out", "w").write(answer if isinstance(answer, str)
                                else json.dumps(answer))
    e = dict(env, **kw)
    r = subprocess.run(["python3", "-I", d + "/run-role-agent.py",
                        "example"] + list(extra), input=stdin, env=e,
                       capture_output=True, text=True)
    out = json.loads(r.stdout) if r.stdout.startswith("{") else None
    return r, out

def card(**k):
    c = {"key": "k", "title": "t", "body": "b", "labels": ["ci"]}
    c.update(k)
    return c

def ans(*cards):
    return {"cards": list(cards), "summary": "s", "journal": {}}

r, o = run(ans(card(title="Fix the build")))
check("good output: exit 0, one card", r.returncode == 0
      and o["cards"] == [card(title="Fix the build")])
log = json.load(open(t + "/log"))
a = log["argv"]
check("flags: restricted, read-only tools, no mcp, dontAsk, json",
      "--restricted" in a and a[a.index("--tools") + 1] == "Read,Grep,Glob"
      and a[a.index("--disallowedTools") + 1] == "mcp__*"
      and "--strict-mcp-config" in a
      and a[a.index("--permission-mode") + 1] == "dontAsk"
      and a[a.index("--output-format") + 1] == "json"
      and a[a.index("--model") + 1] == "sonnet"
      and "--max-turns" in a and "--max-budget-usd" in a)
dirs = [a[i + 1] for i, x in enumerate(a) if x == "--add-dir"]
check("add-dir: only the repo and the role state dir",
      len(dirs) == 2 and dirs[1] == t + "/state/roles/example"
      and os.path.isdir(dirs[1])
      and not any(".config" in x or ".claude" in x for x in dirs))
check("prompt = role file + input on stdin",
      "# Role: example" in log["stdin"]
      and log["stdin"].endswith("input text"))

r, o = run("{not json")
check("bad JSON: exit 2, logged", r.returncode == 2
      and "not JSON" in r.stderr and not r.stdout)
r, o = run({"cards": "x", "summary": "s", "journal": {}})
check("wrong shape: exit 2", r.returncode == 2)
r, o = run({"cards": [{"title": "x"}], "summary": "s", "journal": {}})
check("card missing fields: exit 2", r.returncode == 2)
r, o = run("x", FAKE_ERR="1")
check("claude error: exit 2", r.returncode == 2
      and "error_max_turns" in r.stderr)
r, o = run("```json\n" + json.dumps(ans(card())) + "\n```")
check("fenced JSON accepted", r.returncode == 0 and len(o["cards"]) == 1)

r, o = run(ans(card(title="x" * 300, body="y" * 9000)))
check("long title cut to 100, body to 4000",
      len(o["cards"][0]["title"]) == 100
      and len(o["cards"][0]["body"]) == 4000)
r, o = run(ans(card(title="ping @octocat now",
                    body="cc @org/team and @bob\nfine")))
c = o["cards"][0]
check("@mentions stripped", "@" not in c["title"] + c["body"]
      and "ping" in c["title"] and "fine" in c["body"])
r, o = run(ans(card(labels=["role:ci", "bogus", "manager", "flake"])))
check("unknown labels dropped", o["cards"][0]["labels"]
      == ["role:ci", "flake"])
r, o = run(ans(*[card(key="k%d" % i, title="c%d" % i)
                 for i in range(5)]))
check("5 cards -> 3", [x["key"] for x in o["cards"]]
      == ["k0", "k1", "k2"])

r, o = run(ans(card()), "--dry-run")
check("--dry-run prints the cards", r.returncode == 0 and o["cards"])
open(t + "/in.txt", "w").write("from file")
r, o = run(ans(card()), "--input", t + "/in.txt", stdin="ignored")
check("--input FILE is the input",
      json.load(open(t + "/log"))["stdin"].endswith("from file"))
r = subprocess.run(["python3", "-I", d + "/run-role-agent.py", "nope"],
                   env=env, capture_output=True, text=True, input="")
check("unknown role: exit 2", r.returncode == 2)
r = subprocess.run(["python3", "-I", d + "/run-role-agent.py", "../x"],
                   env=env, capture_output=True, text=True, input="")
check("bad role name: exit 2", r.returncode == 2)
os.makedirs(t + "/state", exist_ok=True)
open(t + "/state/STOP-ALL", "w").close()
os.remove(t + "/log")
r, o = run(ans(card()))
check("STOP-ALL: exit 0, claude not started", r.returncode == 0
      and not os.path.exists(t + "/log"))
sys.exit(1 if fails else 0)
EOF
