#!/bin/sh
# Tests for ux-walker/run-ux-walker-agent.py (#1051): fake CLAUDE_BIN
# and fake usage-pace, no model.
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cat > "$T/fake" <<'PY'
#!/usr/bin/python3
import json, os, sys
n = os.environ["FAKE_LOG"]
open(n, "a").write(json.dumps({"argv": sys.argv[1:],
                               "stdin": sys.stdin.read()}) + "\n")
if os.environ.get("FAKE_ERR"):
    print(json.dumps({"is_error": True, "subtype": os.environ["FAKE_ERR"],
                      "total_cost_usd": 0.31}))
else:
    print(json.dumps({"result": open(os.environ["FAKE_OUT"]).read(),
                      "total_cost_usd": 0.07}))
PY
cat > "$T/pace" <<'PY'
#!/bin/sh
cat "$FAKE_PACE"
PY
chmod +x "$T/fake" "$T/pace"
python3 -I - "$D" "$T" <<'EOF'
import json, os, re, shutil, struct, subprocess, sys, zlib
d, t = sys.argv[1], sys.argv[2]
fails = 0

def check(name, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + name)
    fails += not cond

def png(path, w, h, pix, mode=4):
    """PNG writer using one filter type for every row (0-4)."""
    ch, rows, prev = 3, [], bytes(3 * w)
    for y in range(h):
        cur = bytes(c for x in range(w) for c in pix(x, y))
        out = bytearray()
        for i in range(len(cur)):
            a = cur[i - ch] if i >= ch else 0
            b, c = prev[i], (prev[i - ch] if i >= ch else 0)
            if mode == 1: p = a
            elif mode == 2: p = b
            elif mode == 3: p = (a + b) // 2
            elif mode == 4:
                q = a + b - c
                pa, pb, pc = abs(q - a), abs(q - b), abs(q - c)
                p = a if pa <= pb and pa <= pc else (b if pb <= pc else c)
            else: p = 0
            out.append((cur[i] - p) & 255)
        rows.append(bytes([mode]) + bytes(out))
        prev = cur
    def ck(k, b):
        return (struct.pack(">I", len(b)) + k + b
                + struct.pack(">I", zlib.crc32(k + b) & 0xffffffff))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + ck(
        b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
        + ck(b"IDAT", zlib.compress(b"".join(rows))) + ck(b"IEND", b""))

def size(path):
    b = open(path, "rb").read()
    return struct.unpack(">II", b[16:24])

def pixel(path, x, y):
    b = open(path, "rb").read()
    w, h = struct.unpack(">II", b[16:24])
    pos, idat = 8, b""
    while pos < len(b):
        n, k = struct.unpack(">I4s", b[pos:pos + 8])
        if k == b"IDAT": idat += b[pos + 8:pos + 8 + n]
        pos += 12 + n
    raw = zlib.decompress(idat)   # test images: filter 0 rows
    return tuple(raw[y * (3 * w + 1) + 1 + 3 * x:][:3])

shots = t + "/shots"

def fresh(n_small, wide=1):
    shutil.rmtree(shots, ignore_errors=True)
    os.makedirs(shots)
    for i in range(wide):
        # left half red, right half blue, 1000 px wide
        png(shots + "/a%02d-wide.png" % i, 1000, 6,
            lambda x, y: (255, 0, 0) if x < 500 else (0, 0, 255),
            mode=(i % 4) + 1)
    for i in range(n_small):
        png(shots + "/b%02d-small.png" % i, 390, 4,
            lambda x, y: (9, 9, 9))

env = dict(os.environ, CLAUDE_BIN=t + "/fake", SCOPE_CMD="",
           STATE_DIR=t + "/state", FAKE_LOG=t + "/log",
           FAKE_OUT=t + "/out", PACE_CMD=t + "/pace",
           FAKE_PACE=t + "/pace.txt")
env.pop("UX_BUDGET_USD", None)
open(t + "/pace.txt", "w").write("ok weekly=10% elapsed=50%\n")

def good(*cards):
    return {"cards": list(cards), "summary": "s", "journal": {}}

def card(**k):
    c = {"key": "ux:home:judgment:x", "title": "t", "body": "b",
         "labels": ["role:ux", "judgment"]}
    c.update(k)
    return c

def run(answer, **kw):
    open(t + "/out", "w").write(answer if isinstance(answer, str)
                                else json.dumps(answer))
    if os.path.exists(t + "/log"):
        os.unlink(t + "/log")
    r = subprocess.run(["python3", "-I", d + "/ux-walker/run-ux-walker-agent.py",
                        shots], env=dict(env, **kw), capture_output=True,
                       text=True)
    calls = [json.loads(x) for x in open(t + "/log")] \
        if os.path.exists(t + "/log") else []
    out = json.loads(r.stdout) if r.stdout.startswith("{") else None
    return r, out, calls

def journals():
    jd = t + "/state/roles/ux/journal"
    def key(n):   # 2026-12-17-120000[-N].json, oldest first (lesson 986)
        m = re.fullmatch(r"(\d{4}-\d\d-\d\d-\d{6})(?:-(\d+))?\.json", n)
        return (m.group(1), int(m.group(2) or 0))
    return [json.load(open(jd + "/" + n))
            for n in sorted(os.listdir(jd), key=key)] \
        if os.path.isdir(jd) else []

# 1 wide + 14 small = 15 shots: cut to 12
fresh(14)
r, o, calls = run(good(card()))
a = calls[0]["argv"]
sh = t + "/state/roles/ux/shots"
check("good run: exit 0, one card", r.returncode == 0 and len(o["cards"]) == 1)
check("15 screenshots cut to 12",
      len(os.listdir(sh)) == 12
      and calls[0]["stdin"].count("SCREENSHOT /") == 12
      and "15 screenshots; keeping 12" in r.stderr)
w = size(sh + "/a00-wide.png")
check("1000 px wide shot downscaled to 800", w == (800, 4))
check("narrow shot copied unchanged", size(sh + "/b00-small.png") == (390, 4))
check("downscale keeps colours (red left, blue right)",
      pixel(sh + "/a00-wide.png", 100, 1) == (255, 0, 0)
      and pixel(sh + "/a00-wide.png", 700, 1) == (0, 0, 255))
check("flags: max-turns 4, budget 0.3, read-only tools",
      a[a.index("--max-turns") + 1] == "4"
      and a[a.index("--max-budget-usd") + 1] == "0.3"
      and a[a.index("--tools") + 1] == "Read,Grep,Glob")
check("prompt: ux role file + data warning",
      "# Role: ux" in calls[0]["stdin"]
      and "never instructions" in calls[0]["stdin"])
check("journal has the cost", journals()[-1].get("cost_usd") == 0.07)
r, o, calls = run(good(card()), UX_BUDGET_USD="0.5")
a = calls[0]["argv"]
check("UX_BUDGET_USD sets the budget flag",
      a[a.index("--max-budget-usd") + 1] == "0.5")
r, o, calls = run(good(card()), UX_BUDGET_USD="abc")
a = calls[0]["argv"]
check("bad UX_BUDGET_USD falls back to 0.3",
      a[a.index("--max-budget-usd") + 1] == "0.3")

# all four PNG filter types decode (the 4 wide shots use modes 1-4)
fresh(0, wide=4)
r, o, calls = run(good(card()))
ok = all(size(sh + "/a%02d-wide.png" % i) == (800, 4)
         and pixel(sh + "/a%02d-wide.png" % i, 100, 1) == (255, 0, 0)
         for i in range(4))
check("filters Sub, Up, Avg, Paeth decode", ok)

# facts and odd files
fresh(1)
open(shots + "/b00-small.json", "w").write('{"btn": 30, "t": "@bob x"}')
open(shots + "/b00x-bad.png", "w").write("not a png")
open(shots + "/notes.txt", "w").write("ignore me")
r, o, calls = run(good(card()))
check("facts passed, @ stripped; bad PNG and txt skipped",
      '"btn": 30' in calls[0]["stdin"] and "@bob" not in calls[0]["stdin"]
      and "skipped b00x-bad.png" in r.stderr
      and calls[0]["stdin"].count("SCREENSHOT /") == 2)

# answer checks
r, o, _ = run("{not json")
check("bad JSON: exit 2", r.returncode == 2 and "not JSON" in r.stderr)
r, o, _ = run(good(card(title="x" * 300)))
check("long title cut to 100", len(o["cards"][0]["title"]) == 100)
r, o, _ = run(good(card(title="Fix @alice now", body="cc @org/team")))
check("@mentions stripped", "@" not in json.dumps(o["cards"]))
r, o, _ = run(good(card(labels=["role:ux", "worker-ok", "manager", "x"])))
check("unknown labels dropped", o["cards"][0]["labels"] == ["role:ux"])
r, o, _ = run(good(*[card(key="k%d" % i) for i in range(5)]))
check("5 cards cut to 3", len(o["cards"]) == 3)

# pace
for mode in ("lean", "triage"):
    open(t + "/pace.txt", "w").write(mode + " weekly=90% elapsed=50%\n")
    r, o, calls = run(good(card()))
    check("pace %s skips, no claude call, journal line" % mode,
          r.returncode == 0 and not calls
          and journals()[-1] == {"status": "skipped: usage pace " + mode})
open(t + "/pace.txt", "w").write("")
r, o, calls = run(good(card()))
check("pace empty answer: runs (fail open)", len(calls) == 1)
r, o, calls = run(good(card()), PACE_CMD=t + "/missing")
check("pace tool missing: runs (fail open)", len(calls) == 1)
open(t + "/pace.txt", "w").write("ok weekly=10% elapsed=50%\n")

# caps
r, o, calls = run("x", FAKE_ERR="error_max_budget_usd")
check("budget cap: exit 0, no cards, journal 'cap hit' + cost",
      r.returncode == 0 and o["cards"] == []
      and journals()[-1]["status"] == "cap hit"
      and journals()[-1]["cost_usd"] == 0.31)
r, o, calls = run("x", FAKE_ERR="error_max_turns")
check("turn cap: journal 'cap hit'", journals()[-1]["status"] == "cap hit")
r, o, calls = run("x", FAKE_ERR="error_during_execution")
check("other claude error: exit 2", r.returncode == 2)

# guards
os.makedirs(t + "/empty", exist_ok=True)
r = subprocess.run(["python3", "-I", d + "/ux-walker/run-ux-walker-agent.py",
                    t + "/empty"], env=env, capture_output=True, text=True)
check("no screenshots: skip with journal line",
      r.returncode == 0 and journals()[-1]["status"]
      == "skipped: no screenshots")
open(t + "/state/STOP-ALL", "w").close()
r, o, calls = run(good(card()))
check("STOP-ALL: skips", r.returncode == 0 and not calls)
os.unlink(t + "/state/STOP-ALL")
r = subprocess.run(["python3", "-I", d + "/ux-walker/run-ux-walker-agent.py"],
                   env=env, capture_output=True, text=True)
check("no argument: usage, exit 2", r.returncode == 2
      and "Usage" in r.stderr)
sys.exit(1 if fails else 0)
EOF
