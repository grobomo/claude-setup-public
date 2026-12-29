#!/bin/sh
# Tests for ux-walker/file-ux-cards.py (#1050): fake board, secretary and gh.
set -eu
D=$(cd "$(dirname "$0")/../ux-walker" && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/board" <<'SH'
#!/bin/sh
echo "$@" >> "$FAKE/calls"
case "$1" in
list) cat "$FAKE/open" 2>/dev/null || true ;;
add) n=$(wc -l < "$FAKE/open" 2>/dev/null || echo 0)
  echo "[Queued] #$((100+n)) $3" >> "$FAKE/open"; echo "filed #$((100+n))" ;;
esac
SH
cat > "$T/sec" <<'SH'
#!/bin/sh
echo "$@" >> "$FAKE/sec"
SH
cat > "$T/gh" <<'SH'
#!/bin/sh
echo "$@" >> "$FAKE/gh"
case "$1 $2" in
"issue list") cat "$FAKE/closed" 2>/dev/null || echo "[]" ;;
esac
SH
chmod +x "$T/board" "$T/sec" "$T/gh"
mkdir "$T/fake"
python3 -I - "$D" "$T" <<'PY'
import datetime, json, os, subprocess, sys
d, t = sys.argv[1], sys.argv[2]
fails = 0
def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond
env = dict(os.environ, BOARD=t + "/board", SECRETARY=t + "/sec", GH=t + "/gh",
           CI_REPO="o/code", REPO="o/board", STATE_DIR=t + "/state", FAKE=t + "/fake")
def reset():
    for f in os.listdir(t + "/fake"):
        os.unlink(t + "/fake/" + f)
    subprocess.run(["rm", "-rf", t + "/state"])
def run(findings, *extra):
    return subprocess.run(["python3", "-I", d + "/file-ux-cards.py"] + list(extra),
                          input=json.dumps({"findings": findings}),
                          env=env, capture_output=True, text=True)
def f(**k):
    c = {"key": "ux:list:tap-size:btn-a", "title": "Tap target too small",
         "body": "b", "kind": "rule"}
    c.update(k)
    return c
def adds():
    p = t + "/fake/calls"
    return [c for c in open(p).read().splitlines() if c.startswith("add ")] if os.path.exists(p) else []
def mem(name):
    p = t + "/state/roles/ux/" + name
    return open(p).read() if os.path.exists(p) else ""
def closed(rows):
    json.dump(rows, open(t + "/fake/closed", "w"))
def ago(days):
    return (datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(days=days)
            ).strftime("%Y-%m-%dT%H:%M:%SZ")
def cc(key, days, *labels):
    return {"title": key + ": old", "closedAt": ago(days), "labels": [{"name": l} for l in ("role:ux",) + labels]}

reset()
r = run([f()]); r2 = run([f()])
check("same input twice: filed once", r.returncode == 0 and len(adds()) == 1
      and "dup: ux:list:tap-size:btn-a" in r2.stdout)
check("title starts with the key", " ux:list:tap-size:btn-a: Tap target too small " in adds()[0] + " ")
check("labels: role:ux, manager, P4; no worker-ok without fix and test",
      "--label role:ux --label manager --label P4" in adds()[0] and "worker-ok" not in adds()[0])
check("proposals has one filed row", len(mem("proposals.jsonl").splitlines()) == 1)

reset()
r = run([f(kind="judgment", key="ux:list:confusing:hdr")])
check("judgment count 1: nothing filed, seen.json says 1",
      adds() == [] and json.loads(mem("seen.json"))["ux:list:confusing:hdr"]["count"] == 1)
r = run([f(kind="judgment", key="ux:list:confusing:hdr")])
check("judgment count 2: filed", len(adds()) == 1)
reset()
run([f(kind="flow", key="ux:flow:open-card")]); 
check("failed flow count 1: nothing filed", adds() == [])
run([f(kind="flow", key="ux:flow:open-card")])
check("failed flow count 2: filed", len(adds()) == 1)

reset()
closed([cc("ux:list:tap-size:btn-a", 400, "wontfix")])
run([f()])
check("wontfix closed card (even old) is never refiled",
      adds() == [] and "ux:list:tap-size:btn-a" in mem("known-ok.json"))
closed([])
run([f()])
check("known-ok.json outlives the closed card list", adds() == [])

reset()
closed([cc("ux:list:tap-size:btn-a", 5)])
run([f()])
check("card closed 5 days ago blocks", adds() == [])
reset()
closed([cc("ux:list:tap-size:btn-a", 40)])
run([f()])
check("card closed 40 days ago (not wontfix) does not block", len(adds()) == 1)

reset()
run([f()])
subprocess.run(["rm", "-f", t + "/fake/open"])  # board forgot it; proposals did not
run([f()])
check("proposals.jsonl dedups when the board list does not", len(adds()) == 1)

reset()
fs = [f(kind="judgment", key="ux:j:aaaa:1"), f(kind="rule", key="ux:r:bbbb:1"),
      f(kind="flow", key="ux:f:cccc:1"), f(kind="rule", key="ux:r:dddd:2"),
      f(kind="rule", key="ux:r:eeee:3")]
run(fs)
a = adds()
check("5 findings -> 3 cards in one run, all rules (judgment, flow wait)",
      len(a) == 3 and all("ux:r:" in x for x in a))
run(fs)
check("next run: the 2 waiting findings file (count 2), nothing twice",
      len(adds()) == 5 and len(set(adds())) == 5)
reset()
cap = [f(kind="flow", key="ux:f:c%d:1" % i) for i in range(2)] + [f(kind="judgment", key="ux:j:d%d:1" % i) for i in range(2)]
run(cap); run(cap)
check("cap 3 also for count-2 findings, flows before judgment",
      len(adds()) == 3 and sum("ux:f:" in x for x in adds()) == 2)

reset()
run([f(fix_file="a/b.css", test="test_x.sh"), f(key="ux:r:two:1", fix_file="a.css, b.css", test="t"),
     f(key="ux:r:three:1", fix_file="a.css"), f(key="ux:j:four:1", kind="judgment", fix_file="a.css", test="t")])
check("worker-ok only for rule + one file + test",
      sum("worker-ok" in x for x in adds()) == 1 and "worker-ok" in adds()[0])

reset()
run([f(key="ux:list-li-nth-of-type-%d-btn:tap" % n) for n in (2, 3, 5)])
check("rows differing only in nth-of-type: 1 card, no nth, body says 3 rows (#3358)",
      len(adds()) == 1 and "nth-of-type" not in adds()[0]
      and "ux:list-li-btn:tap:" in adds()[0]
      and "3 rows" in open(t + "/fake/sec").read())

reset()
run([f(key="ux:list-open:tap44:#help"), f(key="ux:list-scroll:tap44:#help")])
check("two views of one element: 1 card, view-free key, body names both views (#3842)",
      len(adds()) == 1 and " ux:list:tap44:#help: " in adds()[0] + " "
      and "list-open" not in adds()[0].split(" -F ")[0]
      and "list-open, list-scroll" in open(t + "/fake/sec").read())
reset()
open(t + "/fake/open", "w").write("[Queued] #7 ux:list-open:tap44:#help: old\n")
run([f(key="ux:list-scroll:tap44:#help")])
check("open card with the old per-view key counts as filed (#3842)", adds() == [])
reset()
closed([cc("ux:list-open:tap44:#help", 5)])
run([f(key="ux:list-scroll:tap44:#help")])
check("recently closed old per-view card blocks too (#3842)", adds() == [])

reset()
r = run([f(key="bad"), f(kind="nope", key="ux:x:yyyy:1"), f(key="has space ux")])
check("bad key, kind and spaced key skipped", adds() == [] and r.stderr.count("skipped") == 3)
reset()
run([f(title="@bob " + "x" * 300)])
check("mention stripped, title <= 100", "@" not in adds()[0] and len(adds()[0].split(" -F ")[0].split(" ", 2)[2]) <= 100)

reset()
r = run([f()], "--dry-run")
check("dry-run: no add, no memory, prints plan",
      adds() == [] and mem("seen.json") == "" and "would file" in r.stdout and r.returncode == 0)
# UX_MAX_CARDS (#1315): 0 = dry run, 2 lowers the cap, junk = 3
three = [f(key="ux:r:a:1"), f(key="ux:r:b:1"), f(key="ux:r:c:1")]
for val, n, dry in (("0", 0, True), ("2", 2, False), ("x", 3, False)):
    reset(); env["UX_MAX_CARDS"] = val
    r = run(three)
    check("UX_MAX_CARDS=%s: %d filed" % (val, n),
          len(adds()) == n and ("would file" in r.stdout) == dry
          and (mem("seen.json") == "") == dry)
env.pop("UX_MAX_CARDS")

reset()
os.makedirs(t + "/state"); open(t + "/state/STOP-ALL", "w").close()
r = run([f()])
check("STOP-ALL skips", r.returncode == 0 and adds() == [] and "STOP-ALL" in r.stdout)
reset()
open(t + "/fake/closed", "w").write("not json")
r = run([f()])
check("closed list unreadable: exit 2, nothing filed", r.returncode == 2 and adds() == [])
r = subprocess.run(["python3", "-I", d + "/file-ux-cards.py"], input="nope", env=env,
                   capture_output=True, text=True)
check("bad JSON: exit 2", r.returncode == 2)
reset()
jd = t + "/state/roles/ux/journal"
os.makedirs(jd)
open(jd + "/2026-12-17-120000.json", "w").write('{"status": "ok"}')
run([f()]); run([f()])
j = json.load(open(jd + "/2026-12-17-120000.json"))
check("journal: cards_filed stamped (int, status kept)",
      j["status"] == "ok" and isinstance(j.get("cards_filed"), int)
      and j["cards_filed_today"] >= j["cards_filed"])
sys.exit(1 if fails else 0)
PY
