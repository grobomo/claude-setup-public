#!/usr/bin/env python3
"""runsteps (#1755): play a scenario's steps against a running hub, then check expect.json.

usage: runsteps.py SCENARIO_DIR     env: HUB_SOCK HUB_CLOCK_FILE HARNESS_DIR
steps file, one per line (# comments, blank lines ok):
  call METHOD PATH [JSON] [as=AGENT] [status=N] [-> NAME]
                                      call the hub (as AGENT, default "harness"; status=N
                                      expects that HTTP code); save the JSON answer as NAME;
                                      {NAME.a.b} in later lines is replaced by the saved value
  kill                                SIGKILL the server, start it again on the same db (#1792)
  jump -2h / jump +1d                 clock jump either way, also back (#1792)
  advance 15m                         move the fake clock (the only way time passes)
  claude SCRIPT.json [exit=N]         run fake claude -p with that script; check its exit code
  tick [exit=N]                       run modules/clock/tick.py once (real tick, hub time from the fake clock)
expect.json: list of checks
  {"call": "GET /tasks/{t.id}", "match": {"state": "ready"}}        answer has these fields
  {"call": "GET /events?after=0", "list": "events", "where": {"type": "lease.expired"}, "count": 1}
Exit 0 all good, 1 on the first failure (the reason is printed).
"""
import json, os, re, signal, subprocess, sys

here = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, here)
import hubclient  # noqa: E402

sock = os.environ["HUB_SOCK"]
saved = {}

def fail(msg):
    print(f"FAIL: {msg}")
    sys.exit(1)

def subst(s):
    def one(m):
        v = saved
        for part in m.group(1).split("."):
            try:
                v = v[part]
            except (KeyError, TypeError):
                fail(f"no saved value {m.group(1)}")
        return str(v)
    return re.sub(r"\{([A-Za-z_][\w.]*)\}", one, s)

def do_call(spec):
    m = re.match(r"(\w+)\s+(\S+)\s*(.*)$", spec)
    if not m:
        fail(f"bad call line: {spec}")
    method, path, rest = m.groups()
    rest = subst(rest)
    name = None
    if "->" in rest:
        rest, name = (x.strip() for x in rest.rsplit("->", 1))
    opts = dict(re.findall(r"\s(as|status)=(\S+)", " " + rest))
    rest = re.sub(r"\s(as|status)=\S+", "", " " + rest).strip()
    body = json.loads(rest) if rest else None
    status, ans = hubclient.call(sock, method, subst(path), body, token=opts.get("as", "harness"))
    if "status" in opts and status != int(opts["status"]):
        fail(f"call {spec}: HTTP {status} {ans}, wanted {opts['status']}")
    return status, ans, name

def subset(want, got):
    if isinstance(want, dict):
        return isinstance(got, dict) and all(k in got and subset(v, got[k]) for k, v in want.items())
    return want == got

scn = sys.argv[1]
for n, raw in enumerate(open(os.path.join(scn, "steps")), 1):
    line = raw.strip()
    if not line or line.startswith("#"):
        continue
    verb, _, rest = line.partition(" ")
    if verb == "call":
        status, ans, name = do_call(rest)
        if status >= 400 and "status=" not in rest:
            fail(f"steps line {n}: {line} -> HTTP {status} {ans}")
        if name:
            saved[name] = ans
    elif verb == "advance":
        r = subprocess.run(["bash", "-c", 'source "$1/clock.sh"; clock_advance "$2"', "_", here, rest.strip()])
        if r.returncode:
            fail(f"steps line {n}: advance {rest}")
    elif verb == "kill":
        pid = int(open(os.path.join(os.path.dirname(os.environ["HUB_CLOCK_FILE"]), "hub.pid")).read())
        os.kill(pid, signal.SIGKILL)
        if subprocess.run([os.environ["HUB_START"]]).returncode:
            fail(f"steps line {n}: server did not come back after kill")
    elif verb == "jump":
        m = re.match(r"([+-])(\d+[smhd]?)$", rest.strip())
        if not m:
            fail(f"steps line {n}: bad jump {rest}")
        r = subprocess.run(["bash", "-c", 'source "$1/clock.sh"; s=$(clock_to_seconds "$3") && clock_set $(( $(clock_now) $2 s ))', "_", here, m.group(1), m.group(2)])
        if r.returncode:
            fail(f"steps line {n}: jump {rest}")
    elif verb == "claude":
        parts = rest.split()
        want = int(parts[1].split("=")[1]) if len(parts) > 1 else 0
        env = dict(os.environ, FAKE_CLAUDE_SCRIPT=os.path.join(scn, parts[0]), HARNESS_DIR=here)
        r = subprocess.run([os.path.join(here, "fake-claude"), "-p", "--output-format", "json", "go"], env=env, capture_output=True)
        if r.returncode != want:
            fail(f"steps line {n}: claude exit {r.returncode}, wanted {want}")
    elif verb == "tick":
        want = int(rest.split("=")[1]) if rest.strip() else 0
        tickpy = os.path.join(here, "..", "..", "modules", "clock", "tick.py")
        r = subprocess.run([sys.executable, "-I", tickpy], env=dict(os.environ, HUB_TOKEN="clock", HUB_MIRROR=os.path.join(os.path.dirname(os.environ["HUB_CLOCK_FILE"]), "mirror.json")), capture_output=True)
        if r.returncode != want:
            fail(f"steps line {n}: tick exit {r.returncode}, wanted {want}: {r.stdout.decode()[-300:]} {r.stderr.decode()[-300:]}")
    else:
        fail(f"steps line {n}: unknown verb {verb}")

for i, chk in enumerate(json.load(open(os.path.join(scn, "expect.json"))), 1):
    status, ans, _ = do_call(chk["call"])
    if status >= 400:
        fail(f"expect {i}: {chk['call']} -> HTTP {status} {ans}")
    if "match" in chk:
        chk["match"] = json.loads(subst(json.dumps(chk["match"])))  # {NAME.x} in wanted values too
    if "match" in chk and not subset(chk["match"], ans):
        fail(f"expect {i}: {chk['call']} answered {json.dumps(ans)}, wanted {json.dumps(chk['match'])}")
    if "list" in chk:
        items = (ans or {}).get(chk["list"], []) if isinstance(ans, dict) else ans
        got = [x for x in items if subset(chk.get("where", {}), x)]
        if len(got) != chk["count"]:
            fail(f"expect {i}: {chk['call']}: {len(got)} items match {chk.get('where')}, wanted {chk['count']}")
print("ok: all steps and checks passed")
