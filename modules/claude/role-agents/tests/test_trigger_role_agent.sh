#!/bin/sh
# Tests for trigger-role-agent.py (#989): fake runner, filer and
# usage-pace, no model, no network.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$D/trigger-role-agent.py}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/runner" <<'SH'
#!/bin/sh
cat > "$FAKE/runner-in"
[ -e "$FAKE/append" ] && echo '{"run_id": 77, "triaged": false}' >> "$STATE_DIR/roles/ci/inbox.jsonl"
[ -e "$FAKE/runner-rc" ] && exit "$(cat "$FAKE/runner-rc")"
[ -e "$FAKE/runner-fail" ] && { echo boom >&2; exit 5; }
echo '{"cards": [], "summary_chars": 1}'
SH
cat > "$T/filer" <<'SH'
#!/bin/sh
cat > "$FAKE/filer-in"
[ -e "$FAKE/filer-fail" ] && exit 4
exit 0
SH
cat > "$T/pace" <<'SH'
#!/bin/sh
echo "${FAKE_PACE:-ok} weekly=1% elapsed=1%"
SH
# ux chain fakes (#1315): flows, agent, ux filer
cat > "$T/uxflows" <<'SH'
#!/bin/sh
touch "$FAKE/flows-ran"
[ -e "$FAKE/flows-rc" ] && exit "$(cat "$FAKE/flows-rc")"
mkdir -p "$1"
echo '{"findings": [{"key": "ux:list:tap44:btn", "title": "t", "body": "b", "kind": "rule"}]}' > "$1/findings.json"
SH
cat > "$T/uxagent" <<'SH'
#!/bin/sh
echo "$1" > "$FAKE/agent-dir"
[ -e "$FAKE/agent-rc" ] && exit "$(cat "$FAKE/agent-rc")"
echo 'note line'
echo '{"cards": [{"key": "ux:list:judgment:wording", "title": "w", "body": "wb", "labels": ["role:ux"]}]}'
SH
cat > "$T/uxfiler" <<'SH'
#!/bin/sh
cat > "$FAKE/uxfiler-in"
echo "cap=${UX_MAX_CARDS:-unset}" > "$FAKE/uxfiler-env"
[ -e "$FAKE/uxfiler-fail" ] && exit 4
[ "${UX_MAX_CARDS:-}" = 0 ] && echo "would file: w worker-ok=False key=ux:list:judgment:wording"
exit 0
SH
chmod +x "$T/runner" "$T/filer" "$T/pace" "$T/uxflows" "$T/uxagent" "$T/uxfiler"
python3 -I - "$S" "$T" <<'EOF2'
import json, os, subprocess, sys
s, t = sys.argv[1], sys.argv[2]
fails = 0
NOW = 1800000000            # 2027-01-15
def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond
def iso(x):
    import datetime
    return datetime.datetime.fromtimestamp(
        x, datetime.timezone.utc).strftime("%FT%TZ")
n = [0]
def setup(entries, **extra):
    """Fresh state dir; returns env."""
    n[0] += 1
    st = f"{t}/st{n[0]}"
    fk = f"{t}/fk{n[0]}"
    os.makedirs(f"{st}/roles/ci"); os.makedirs(fk)
    with open(f"{st}/roles/ci/inbox.jsonl", "w") as f:
        for e in entries:
            f.write((e if isinstance(e, str) else json.dumps(e)) + "\n")
    env = dict(os.environ, STATE_DIR=st, FAKE=fk, TRIGGER_NOW=str(NOW),
               ROLE_RUNNER=t + "/runner", ROLE_FILER=t + "/filer",
               PACE_CMD=t + "/pace")
    env.update(extra)
    return env, st, fk
def run(env):
    r = subprocess.run([sys.executable, "-I", s, "ci"], env=env,
                       capture_output=True, text=True)
    return r.returncode, r.stdout + r.stderr
def inbox(st):
    return [json.loads(x) for x in open(
        f"{st}/roles/ci/inbox.jsonl") if x.startswith("{")]
def new(i): return {"run_id": i, "triaged": False}

# no new entries
env, st, fk = setup([{"run_id": 1, "triaged": iso(NOW - 60)}])
rc, out = run(env)
check("no new entries: exit 0, quiet, no run",
      rc == 0 and out == "" and not os.path.exists(fk + "/runner-in"))
env, st, fk = setup([])
os.remove(f"{st}/roles/ci/inbox.jsonl")
rc, out = run(env)
check("no inbox file: exit 0, quiet", rc == 0 and out == "")

# cooldown
env, st, fk = setup([new(1)])
open(f"{st}/roles/ci/last-run", "w").write(str(NOW - 10 * 60))
rc, out = run(env)
check("cooldown 10 min: no run",
      rc == 0 and "cooldown" in out
      and not os.path.exists(fk + "/runner-in"))
open(f"{st}/roles/ci/last-run", "w").write(str(NOW - 31 * 60))
rc, out = run(env)
check("cooldown over (31 min): runs",
      os.path.exists(fk + "/runner-in"))

# pace
for mode in ("lean", "triage"):
    env, st, fk = setup([new(1)], FAKE_PACE=mode)
    rc, out = run(env)
    check(f"pace {mode}: no run, logged",
          rc == 0 and f"pace {mode}; skipping" in out
          and not os.path.exists(fk + "/runner-in")
          and not os.path.exists(f"{st}/roles/ci/last-run"))
env, st, fk = setup([new(1)], PACE_CMD=t + "/missing")
rc, out = run(env)
check("pace tool missing: fails open, runs",
      os.path.exists(fk + "/runner-in"))

# STOP-ALL
env, st, fk = setup([new(1)])
open(st + "/STOP-ALL", "w").close()
rc, out = run(env)
check("STOP-ALL: no run",
      rc == 0 and not os.path.exists(fk + "/runner-in"))

# success: marked, old triaged dropped, input is only the new ones
old = {"run_id": 9, "triaged": iso(NOW - 8 * 86400)}
recent = {"run_id": 8, "triaged": iso(NOW - 2 * 86400)}
env, st, fk = setup([old, recent, new(1), "not json", new(2)])
rc, out = run(env)
rows = inbox(st) if rc == 0 else []
ids = [r.get("run_id") for r in rows]
check("success: exit 0, runner got only new entries as JSON lines",
      rc == 0 and [json.loads(x)["run_id"] for x in
                   open(fk + "/runner-in")] == [1, 2])
check("success: new entries marked with a time",
      all(r["triaged"] for r in rows if r["run_id"] in (1, 2)))
check("success: >7 day old triaged dropped, recent kept",
      9 not in ids and 8 in ids)
check("success: junk line kept as it was",
      "not json\n" in open(f"{st}/roles/ci/inbox.jsonl").read())
check("success: stamp written, filer got the output",
      open(f"{st}/roles/ci/last-run").read().strip() == str(NOW)
      and os.path.exists(fk + "/filer-in")
      and not os.path.exists(f"{st}/roles/ci/last-output.json.tmp"))

# watcher appends while the runner works: kept, still untriaged
env, st, fk = setup([new(1)])
open(fk + "/append", "w").close()
rc, out = run(env)
rows = {r["run_id"]: r for r in inbox(st)}
check("append during run: kept untriaged, handled one marked",
      rows[77]["triaged"] is False and rows[1]["triaged"])

# runner failure
env, st, fk = setup([new(1)])
open(fk + "/runner-fail", "w").close()
rc, out = run(env)
check("runner fail: exit 0, nothing marked, logged",
      rc == 0 and not inbox(st)[0]["triaged"] and "runner failed" in out
      and not os.path.exists(fk + "/filer-in"))
env2 = dict(env, TRIGGER_NOW=str(NOW + 60))
rc, out = run(env2)
check("runner fail: next run inside cooldown waits", "cooldown" in out)
os.remove(fk + "/runner-fail")
rc, out = run(dict(env, TRIGGER_NOW=str(NOW + 31 * 60)))
check("runner fail: retry after cooldown marks",
      inbox(st)[0]["triaged"])

# filer fails: stay untriaged (the filer dedups, so a retry is safe)
env, st, fk = setup([new(1)])
open(fk + "/filer-fail", "w").close()
rc, out = run(env)
check("filer fail: nothing marked", rc == 0
      and not inbox(st)[0]["triaged"] and "filer failed" in out)

# filer missing
env, st, fk = setup([new(1)], ROLE_FILER=t + "/nofiler")
rc, out = run(env)
lo = f"{st}/roles/ci/last-output.json"
check("filer missing: logged, last-output.json written, marked",
      "no filer yet" in out and os.path.exists(lo)
      and json.load(open(lo))["summary_chars"] == 1
      and inbox(st)[0]["triaged"])

# entry without run_id must not be marked (None is not an id)
env, st, fk = setup([new(1), {"triaged": False, "note": "no id"}])
rc, out = run(env)
rows = inbox(st)
check("no run_id: stays untriaged, the one with an id is marked",
      rc == 0 and rows[0]["triaged"] and rows[1]["triaged"] is False)

# ux role (#1057): cooldown per entry source, RAM skip
UXFK = [None]
def ux(entries, last_ago=None, rc=None, extra=None, files=()):
    env, st, fk = setup([])
    os.makedirs(f"{st}/roles/ux")
    with open(f"{st}/roles/ux/inbox.jsonl", "w") as f:
        for e in entries:
            f.write(json.dumps(e) + "\n")
    if last_ago is not None:
        open(f"{st}/roles/ux/last-run", "w").write(str(NOW - last_ago))
    if rc is not None:
        open(fk + "/flows-rc", "w").write(str(rc))
    for x in files:
        open(fk + "/" + x, "w").close()
    env.update(UX_FLOWS=t + "/uxflows", UX_AGENT=t + "/uxagent",
               UX_FILER=t + "/uxfiler", **(extra or {}))
    r = subprocess.run([sys.executable, "-I", s, "ux"], env=env,
                       capture_output=True, text=True)
    ran = os.path.exists(fk + "/flows-ran")
    UXFK[0] = fk
    rows = [json.loads(x) for x in open(f"{st}/roles/ux/inbox.jsonl")]
    return r.returncode, r.stdout + r.stderr, ran, rows, st
def wk(i=1): return {"run_id": f"weekly-{i}", "source": "weekly", "triaged": False}
def dp(i=2): return {"run_id": f"deploy-{i}", "source": "deploy", "triaged": False}
DAY = 86400
rc, out, ran, rows, st = ux([wk()], last_ago=6 * DAY)
check("ux weekly, last run 6 days ago: waits", rc == 0 and not ran and "cooldown" in out)
rc, out, ran, rows, st = ux([wk()], last_ago=7 * DAY + 60)
check("ux weekly, last run 7 days + 1 min ago: runs and marks",
      rc == 0 and ran and rows[0]["triaged"])
rc, out, ran, rows, st = ux([dp()], last_ago=23 * 3600)
check("ux deploy, last run 23 h ago: waits", rc == 0 and not ran)
rc, out, ran, rows, st = ux([dp()], last_ago=25 * 3600)
check("ux deploy, last run 25 h ago: runs", rc == 0 and ran and rows[0]["triaged"])
rc, out, ran, rows, st = ux([wk(), dp()], last_ago=2 * DAY)
check("ux weekly + deploy waiting, 2 days: shortest wait counts, both marked",
      rc == 0 and ran and all(r["triaged"] for r in rows))
rc, out, ran, rows, st = ux([wk()])
check("ux weekly, never ran: runs", rc == 0 and ran)
rc, out, ran, rows, st = ux([wk()], last_ago=30 * DAY, rc=3)
check("ux RAM skip (runner rc 3): exit 0, journal line, untriaged, stamp kept",
      rc == 0 and "skipped: RAM" in out and not rows[0]["triaged"]
      and open(f"{st}/roles/ux/last-run").read().strip() == str(NOW - 30 * DAY))
rc, out, ran, rows, st = ux([wk()], rc=3)
check("ux RAM skip on a first run: no stamp left",
      rc == 0 and not os.path.exists(f"{st}/roles/ux/last-run"))
env, st, fk = setup([new(1)])
open(f"{st}/roles/ci/last-run", "w").write(str(NOW - 31 * 60))
rc, out = run(env)
check("ci keeps the 30 min cooldown", rc == 0 and os.path.exists(fk + "/runner-in"))

# #1066: an ok ux run records the head as the last walk; a skip does not
H1, H2 = "a" * 40, "b" * 40
rc, out, ran, rows, st = ux([dict(wk(), head=H1), dict(dp(), head=H2)], last_ago=30 * DAY)
check("ux ok: ux-walk-last = newest entry head",
      open(f"{st}/ux-walk-last").read().strip() == H2)
rc, out, ran, rows, st = ux([dict(wk(), head=H1)], last_ago=30 * DAY, rc=3)
check("ux RAM skip: ux-walk-last not written", not os.path.exists(f"{st}/ux-walk-last"))
rc, out, ran, rows, st = ux([dict(wk(), head="../x")], last_ago=30 * DAY)
check("ux ok, bad head: ignored", not os.path.exists(f"{st}/ux-walk-last"))

# #1315: the live ux path is flows -> agent -> file-ux-cards.py
rc, out, ran, rows, st = ux([wk()])
fk = UXFK[0]
fin = json.load(open(fk + "/uxfiler-in"))["findings"]
check("ux chain: filer gets the flow finding and the agent card as judgment",
      [(x["key"], x["kind"]) for x in fin] ==
      [("ux:list:tap44:btn", "rule"), ("ux:list:judgment:wording", "judgment")])
check("ux chain: agent reads the same walk dir; file-role-cards filer not called",
      open(fk + "/agent-dir").read().strip() == f"{st}/roles/ux/walk"
      and not os.path.exists(fk + "/filer-in") and not os.path.exists(fk + "/runner-in")
      and rows[0]["triaged"])
rc, out, ran, rows, st = ux([wk()], extra={"UX_MAX_CARDS": "0"})
check("ux dry run: cap passed on, would-file line in the journal, marked",
      "ux filer: would file:" in out and "cap=0" in open(UXFK[0] + "/uxfiler-env").read()
      and rows[0]["triaged"])
rc, out, ran, rows, st = ux([wk()], extra={"UX_WALKER_ENABLED": "0"})
check("UX_WALKER_ENABLED=0: skipped, nothing ran, no stamp, untriaged",
      "UX_WALKER_ENABLED=0" in out and not ran and not rows[0]["triaged"]
      and not os.path.exists(f"{st}/roles/ux/last-run"))
env, st2, fk2 = setup([])
os.makedirs(f"{st2}/roles/ux")
open(f"{st2}/roles/ux/inbox.jsonl", "w").write(json.dumps(wk()) + "\n")
open(fk2 + "/agent-rc", "w").write("3")
env.update(UX_FLOWS=t + "/uxflows", UX_AGENT=t + "/uxagent", UX_FILER=t + "/uxfiler")
r = subprocess.run([sys.executable, "-I", s, "ux"], env=env, capture_output=True, text=True)
check("ux agent RAM skip (rc 3): untriaged, filer not called",
      "skipped: RAM (agent)" in r.stdout and not os.path.exists(fk2 + "/uxfiler-in")
      and not json.loads(open(f"{st2}/roles/ux/inbox.jsonl").readline())["triaged"])
rc, out, ran, rows, st = ux([wk()], files=["uxfiler-fail"])
check("ux filer failure: untriaged", "filer failed" in out and not rows[0]["triaged"])
rc, out, ran, rows, st = ux([wk()], rc=2)
check("ux flows failure (rc 2, no findings): untriaged, agent not run",
      "flows failed" in out and not rows[0]["triaged"]
      and not os.path.exists(UXFK[0] + "/agent-dir"))
env, st, fk = setup([new(1)])
rc, out = run(env)
check("other roles still use runner + file-role-cards",
      os.path.exists(fk + "/runner-in") and os.path.exists(fk + "/filer-in")
      and not os.path.exists(fk + "/flows-ran"))

# bad name
r = subprocess.run([sys.executable, "-I", s, "../x"], capture_output=True)
check("bad name: exit 2", r.returncode == 2)
print("FAILED %d" % fails if fails else "all passed")
sys.exit(1 if fails else 0)
EOF2
