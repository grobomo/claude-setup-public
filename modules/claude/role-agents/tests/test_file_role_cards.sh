#!/bin/sh
# Tests for file-role-cards.py (#988): fake board and secretary.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/board" <<'SH'
#!/bin/sh
echo "$@" >> "$FAKE/calls"
case "$1" in
list) cat "$FAKE/open" 2>/dev/null || true ;;
add) n=$(wc -l < "$FAKE/open" 2>/dev/null || echo 0)
  echo "[Queued] #$((100+n)) $3" >> "$FAKE/open"
  cp "$5" "$FAKE/body"; echo "filed #$((100+n))" ;;
esac
SH
cat > "$T/sec" <<'SH'
#!/bin/sh
echo "$@" >> "$FAKE/sec"
SH
cat > "$T/gh" <<'SH'
#!/bin/sh
echo "$@" >> "$FAKE/gh"
SH
chmod +x "$T/board" "$T/sec" "$T/gh"
mkdir "$T/fake"
python3 -I - "$D" "$T" <<'PY'
import json, os, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
fails = 0
def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond
env = dict(os.environ, BOARD=t + "/board", SECRETARY=t + "/sec", GH=t + "/gh",
           CI_REPO="o/code", REPO="o/board",
           STATE_DIR=t + "/state", FAKE=t + "/fake")
def reset():
    for f in os.listdir(t + "/fake"):
        os.unlink(t + "/fake/" + f)
    subprocess.run(["rm", "-rf", t + "/state"])
def run(cards, *extra):
    r = subprocess.run(["python3", "-I", d + "/file-role-cards.py", "ci"]
                       + list(extra), input=json.dumps({"cards": cards}),
                       env=env, capture_output=True, text=True)
    return r
def card(**k):
    c = {"key": "job-xyz", "title": "CI: job-xyz fails", "body": "b", "labels": ["ci"]}
    c.update(k)
    return c
def calls():
    p = t + "/fake/calls"
    return open(p).read().splitlines() if os.path.exists(p) else []
def adds():
    return [c for c in calls() if c.startswith("add ")]
def props():
    p = t + "/state/roles/ci/proposals.jsonl"
    return [json.loads(x) for x in open(p)] if os.path.exists(p) else []

reset()
r = run([card()]); r2 = run([card()])
check("same input twice: filed once", r.returncode == 0 and len(adds()) == 1
      and "dup: job-xyz" in r2.stdout)
check("proposals: one filed line, one dup line",
      [("issue" in p, p.get("dup", False)) for p in props()]
      == [(True, False), (False, True)])
check("secretary queued one role item",
      len(open(t + "/fake/sec").read().splitlines()) == 1
      and open(t + "/fake/sec").read().startswith("add-local role "))
check("labels: role:ci, manager, allowed kept, unknown dropped",
      "--label role:ci --label manager --label ci" in adds()[0]
      and "bogus" not in adds()[0])
lbl_args = "-R o/board -d Role agent card (file-role-cards.py)"
check("every passed label created once in the board repo, role:ci first (#3002)",
      open(t + "/fake/gh").read().splitlines()
      == ["label create " + lb + " " + lbl_args for lb in ("role:ci", "manager", "ci")])

reset()
r = run([card(key=""), card(key="   ", title="Other"), card(key="okay-key", title="okay-key")])
check("empty and blank keys skipped, good one filed",
      len(adds()) == 1 and "empty key" in r.stderr and len(props()) == 1)

reset()
run([card(key="kkkkkk", title="@bob " + "x" * 300, body="hi @alice/team there")])
a = adds()[0]
check("@mention stripped, title cut to 100",
      "@" not in a and len(a.split(" -F ")[0].split(" ", 2)[2]) <= 100)
check("body in tempfile, mention stripped",
      open(t + "/fake/body").read().strip() == "hi  there")

reset()
r = run([card(key="card-%d" % i, title="t%d" % i) for i in range(5)])
check("max 3 cards", len(adds()) == 3 and len(props()) == 3)

reset()
r = run([card(key="job-xyz", title="Fix job xyz")]); r2 = run([card(key="job-xyz", title="Fix job xyz")])
check("key not in title: title becomes KEY: TITLE, run twice, filed once",
      len(adds()) == 1 and " job-xyz: Fix job xyz " in adds()[0] + " "
      and "dup: job-xyz" in r2.stdout)
reset()
run([card(key="k" * 99, title="x" * 100)])
tl = adds()[0].split(" -F ")[0].split(" ", 2)[2]
check("key kept when the cut hits it; title <= 100",
      "k" * 99 in tl and len(tl) <= 100)

reset()
r = run([card(key="ci"), card(key="claude"[:5], title="claud"), card(key="abcdef")])
check("keys under 6 chars rejected (stderr), 6 ok",
      len(adds()) == 1 and r.stderr.count("shorter than 6") == 2)

reset()
r = run([card()], "--dry-run")
check("dry-run: no board call, no state, prints plan",
      calls() == [] and not os.path.exists(t + "/fake/gh") and props() == [] and "would file" in r.stdout
      and r.returncode == 0)

reset()
os.makedirs(t + "/state"); open(t + "/state/STOP-ALL", "w").close()
r = run([card()])
check("STOP-ALL: skips, exit 0", r.returncode == 0 and calls() == []
      and "STOP-ALL set; skipping" in r.stdout)

reset()
r = subprocess.run(["python3", "-I", d + "/file-role-cards.py", "ci"],
                   input="nope", env=env, capture_output=True, text=True)
check("bad JSON: exit 2", r.returncode == 2)
def jdir():
    os.makedirs(t + "/state/roles/ci/journal", exist_ok=True)
    return t + "/state/roles/ci/journal/2026-12-17-120000.json"
def jr():
    return json.load(open(jdir()))
reset()
open(jdir(), "w").write('{"status": "ok"}')
run([card(), card(key="other-key", title="other-key bad")])
check("journal: cards_filed 2, today 2, status kept",
      jr() == {"status": "ok", "cards_filed": 2, "cards_filed_today": 2})
run([card()])  # dup: nothing filed this run
check("journal: dup run -> 0 this run, day total stays 2",
      jr()["cards_filed"] == 0 and jr()["cards_filed_today"] == 2)
reset()
open(jdir(), "w").write('{"status": "ok"}')
run([card()], "--dry-run")
check("journal: dry-run leaves it alone", jr() == {"status": "ok"})
reset()
r = run([card()])
check("journal: none present -> no crash, no file",
      r.returncode == 0 and not os.path.exists(jdir()))
reset()
os.makedirs(t + "/state/roles/ci", exist_ok=True)
open(t + "/state/roles/ci/proposals.jsonl", "w").write(
    '{"t": "2020-01-01T12:00:00Z", "key": "old", "issue": 5}\n')
open(jdir(), "w").write('{"status": "ok"}')
run([card()])
check("journal: old-day rows not counted",
      jr()["cards_filed"] == 1 and jr()["cards_filed_today"] == 1)
def flake(body, **k):
    reset()
    return run([card(labels=["flake"], body=body, **k)])
r = flake("fails on branch a-1 and branch a-1 again")
check("flake: one branch twice skipped", not adds() and "flake needs" in r.stderr)
flake("fails on branch a-1 and branch b-2")
check("flake: two branches filed", len(adds()) == 1)
flake("branch a-1 failed, passed on rerun of same sha")
check("flake: one branch + rerun pass filed", len(adds()) == 1)
r = flake("fails on branch as well as branch claude2/9-x")
check("flake: 'branch as' is no branch (#3041)", not adds() and "flake needs" in r.stderr)
flake("fails on branch main and branch claude2/1-x")
check("flake: branch main + real branch filed", len(adds()) == 1)
reset(); run([card(body="only branch a-1")])
check("ci: one branch card filed", len(adds()) == 1)
sys.exit(1 if fails else 0)
PY
