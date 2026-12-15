#!/bin/bash
# Tests for tools/propose-add-worker (#662). Fake history, meminfo,
# secretary and board; nothing real is touched.
# Usage: bash tests/test_propose_add_worker.sh   (M=path: mutated copy)
D=$(cd "$(dirname "$0")/.." && pwd)
M=${M:-$D/tools/propose-add-worker}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp "$M" "$T/propose-add-worker"
cp "$D/tools/route_admission.py" "$T/"
cat > "$T/sec" <<'S'
import sys, os
open(os.environ["FAKE_LOG"], "a").write("secretary " + " ".join(sys.argv[2:])[:400] + "\n")
sys.exit(int(os.environ.get("SEC_RC", "0")))
S
cat > "$T/board" <<'S'
#!/bin/sh
echo "board $*" | cut -c1-400 >> "$FAKE_LOG"
S
chmod +x "$T/board"
printf 'MemTotal:        2521000 kB\n' > "$T/mem"
export FAKE_LOG=$T/log
PYTHONDONTWRITEBYTECODE=1 python3 -I - "$T" <<'PY'
import importlib.machinery, importlib.util, json, os, sys
T = sys.argv[1]
sys.path.insert(0, T)
ld = importlib.machinery.SourceFileLoader("paw", T + "/propose-add-worker")
spec = importlib.util.spec_from_loader("paw", ld); paw = importlib.util.module_from_spec(spec); ld.exec_module(paw)
import route_admission as ra
P = F = 0
def chk(name, cond, info=""):
    global P, F
    if cond: P += 1; print("PASS ", name)
    else: F += 1; print("FAIL ", name, info)

chk("S1 2462 MB -> 3 accounts", paw.pool_size(2462) == 3)
chk("S2 tiny RAM -> 1", paw.pool_size(500) == 1)
chk("S3 huge RAM -> 8", paw.pool_size(64000) == 8)
chk("S4 names", paw.names(3) == ["claude2", "claude3", "claude4"])
chk("S5 MemTotal parse", paw.mem_total_mb(T + "/mem") == 2461)

chk("H1 no queue", ra.held_by(True, 1, 1, 3) == "")
chk("H2 all busy, ram ok", ra.held_by(True, 3, 5, 3) == "no-account")
chk("H3 all busy, ram no", ra.held_by(False, 3, 5, 3) == "gate")
chk("H4 free account, gate says no", ra.held_by(False, 1, 5, 3) == "gate")
chk("H5 free account, allowed", ra.held_by(True, 1, 5, 3) == "")

NOW = 1_000_000
def rows(held_fn, hours=24, step=600):
    return [{"kind": "admission-shadow", "time": NOW - i * step, "held": held_fn(i)}
            for i in range(hours * 3600 // step)]
chk("R1 all no-account -> yes", paw.held_back(rows(lambda i: "no-account"), NOW)[0])
chk("R2 83% -> yes", paw.held_back(rows(lambda i: "" if i % 6 == 0 else "no-account"), NOW)[0])
chk("R3 only 10 h of rows -> no", not paw.held_back(rows(lambda i: "no-account", 10), NOW)[0])
chk("R4 half no-account -> no", not paw.held_back(rows(lambda i: "no-account" if i % 2 else ""), NOW)[0])
chk("R5 14% gate -> no", not paw.held_back(rows(lambda i: "gate" if i % 7 == 0 else "no-account"), NOW)[0])
chk("R6 rows without held ignored", not paw.held_back([{"kind": "admission-shadow", "time": NOW}], NOW)[0])
chk("R7 old rows ignored", not paw.held_back([
    {"kind": "admission-shadow", "time": NOW - 30 * 86400, "held": "no-account"}], NOW)[0])

def env(**k):
    e = {"STATE_DIR": T + "/st", "ROUTE_HISTORY": T + "/hist.jsonl", "ROUTE_WORKERS": "claude2 claude3",
         "MEMINFO": T + "/mem", "SECRETARY": T + "/sec", "BOARD": T + "/board"}
    e.update(k); return e
def write(rs):
    open(T + "/hist.jsonl", "w").write("".join(json.dumps(r) + "\n" for r in rs) + "not json\n")
def log():
    try: return open(T + "/log").read()
    except OSError: return ""
os.makedirs(T + "/st")
write(rows(lambda i: "no-account"))
r = paw.check(env(), NOW)
chk("C1 proposes claude4", r.startswith("proposed claude4"), r)
chk("C2 one alert and one card", log().count("secretary") == 1 and log().count("board add Waiting on user") == 1, log())
chk("C3 alert says nothing created", "nothing was created" in log() and "needs gsu" in log(), log())
r = paw.check(env(), NOW + 3600)
chk("C4 second call within 7 days skipped", r.startswith("skipped: proposed") and log().count("secretary") == 1, r)
r = paw.check(env(), NOW + 7 * 86400 - 1)
chk("C5 6.99 days still skipped", r.startswith("skipped: proposed"), r)
write([{"kind": "admission-shadow", "time": NOW + 8 * 86400 - i * 600, "held": "no-account"} for i in range(150)])
r = paw.check(env(), NOW + 8 * 86400)
chk("C6 after 7 days proposes again", r.startswith("proposed"), r)
os.remove(T + "/st/add-worker-proposed")
r = paw.check(env(ROUTE_WORKERS="claude2 claude3 claude4"), NOW + 8 * 86400)
chk("C7 pool already at RAM size -> no proposal", r.startswith("skipped: pool"), r)
open(T + "/st/STOP-ALL", "w").close()
r = paw.check(env(), NOW + 8 * 86400)
chk("C8 STOP-ALL", r.startswith("skipped: STOP-ALL"), r)
os.remove(T + "/st/STOP-ALL")
os.environ["SEC_RC"] = "1"
n = log().count("secretary")
r = paw.check(env(), NOW + 8 * 86400)
chk("C9 alert failure: no state, retry later", r.startswith("FAILED") and not os.path.exists(T + "/st/add-worker-proposed"), r)
os.environ["SEC_RC"] = "0"
r = paw.check(env(), NOW + 8 * 86400)
chk("C10 retry works", r.startswith("proposed"), r)
src = open(T + "/propose-add-worker").read()
chk("C11 never creates users", not any(w in src for w in ("useradd", "sudo", "gsu-run")))
print(f"passed {P}, failed {F}")
sys.exit(1 if F else 0)
PY
