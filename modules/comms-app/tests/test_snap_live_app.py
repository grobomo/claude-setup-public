#!/usr/bin/env python3
"""Tests for tools/snap-live-app (#647). Run: python3 -I THIS_FILE.

Plain-Python parts (due rule, retention, dedup of cards, inventory
equals checks) run anywhere. The browser part (a fake page with one
unboxed worker block must fail) needs python playwright and Chrome and
is skipped without them (CI runs it from take-screenshots.sh).
"""
import importlib.machinery
import importlib.util
import os
import re
import stat
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
loader = importlib.machinery.SourceFileLoader("snap", os.path.join(ROOT, "tools", "snap-live-app"))
spec = importlib.util.spec_from_loader("snap", loader)
snap = importlib.util.module_from_spec(spec)
loader.exec_module(snap)

fails = []


def check(name, ok):
    print(("ok   " if ok else "FAIL ") + name, flush=True)
    if not ok:
        fails.append(name)


def fake_board(d, open_rc="0"):
    """A board stand-in: add prints 'Queued: #N title' and logs the call;
    is-open exits with the number in file `rc` (0 open, 1 closed)."""
    p = os.path.join(d, "board")
    with open(p, "w") as f:
        f.write("""#!/bin/sh
case "$1" in
 add) n=$(( $(cat "%(d)s/next" 2>/dev/null || echo 100) + 1 )); echo $n > "%(d)s/next"
      echo "$*" | tr '\n' ' ' >> "%(d)s/log"; echo >> "%(d)s/log"; echo "Queued: #$n $3" ;;
 is-open) exit "$(cat "%(d)s/rc")" ;;
esac
""" % {"d": d})
    os.chmod(p, stat.S_IRWXU)
    with open(os.path.join(d, "rc"), "w") as f:
        f.write(open_rc)
    return p


def calls(d):
    try:
        return open(os.path.join(d, "log")).read().splitlines()
    except OSError:
        return []


# 1. the wiki list equals the tool's checks
inv = open(os.path.join(ROOT, "wiki", "ux-check-inventory.md")).read()
names = set(re.findall(r"^\| `([a-z0-9-]+)` \|", inv, re.M))
check("T1 inventory page lists exactly the tool's checks", names == set(snap.CHECKS) | set(snap.EVENT_CHECKS))
check("T1b inventory has 'every Claude block' card rule", "every Claude block" in inv)

# 1c. page-errors (#848): fake page, fake events
class Ev:
    def __init__(s, **k): s.__dict__.update(k)
class FakePage:
    def __init__(s): s.h = {}
    def on(s, n, f): s.h[n] = f
fp = FakePage()
errs = snap.watch_page(fp)
fp.h["pageerror"](Exception("boom"))
fp.h["console"](Ev(type="log", text="fine"))
fp.h["console"](Ev(type="error", text="bad thing"))
fp.h["console"](Ev(type="error", text="Failed to load resource: net::ERR_FAILED"))
fp.h["response"](Ev(status=200, url="http://x/ok", request=Ev(method="GET")))
fp.h["response"](Ev(status=500, url="http://x/api?t=1", request=Ev(method="GET")))
fp.h["response"](Ev(status=404, url="http://x/gone", request=Ev(method="GET")))
fp.h["response"](Ev(status=403, url="http://x/post", request=Ev(method="POST")))
fp.h["requestfailed"](Ev(method="POST", url="http://x/aborted"))
fp.h["requestfailed"](Ev(method="GET", url="http://x/dead?a=b"))
fp.h["requestfailed"](Ev(method="GET", url="http://x/dead?a=c"))
check("T1c page-errors: errors kept, noise and aborted POSTs not",
      errs == ["script error: boom", "console error: bad thing",
               "HTTP 500: http://x/api", "HTTP 404: http://x/gone", "request failed: http://x/dead"])
fp2 = FakePage(); e2 = snap.watch_page(fp2)
for i in range(30): fp2.h["pageerror"](Exception("e%d" % i))
check("T1d page-errors: capped", len(e2) == snap.MAX_ERRS)

# 2. due rule
now = 1_000_000
check("T2a never run: due", snap.is_due(now, None, False))
check("T2b 1 h ago, nothing in Verify: not due", not snap.is_due(now, now - 3600, False))
check("T2c 6 h ago: due", snap.is_due(now, now - 6 * 3600, False))
check("T2d 40 min ago, ux card in Verify: due", snap.is_due(now, now - 2400, True))
check("T2e 10 min ago, ux card in Verify: not due", not snap.is_due(now, now - 600, True))
cards = [{"status": "Verify", "labels": ["ux"]}, {"status": "Queued", "labels": ["ux"]},
         {"status": "Verify", "labels": ["other"]}]
# labels must exist on the board repo (review of #442: P2, comms-app did not).
# Fixed list of labels known to exist there; widen it only after `gh label list`.
BOARD_LABELS = {"ux", "bug", "by-claude", "pinned", "blocked", "worker-ok"}
check("T2h every label the tool uses exists on the board",
      snap.LABEL in BOARD_LABELS and set(snap.CARD_LABELS) <= BOARD_LABELS)
check("T2f Verify + label ux found", snap.has_verify_card(cards))
check("T2g Queued with label, or Verify without it: no", not snap.has_verify_card(cards[1:]))

# 3. retention: newest 20 stay
with tempfile.TemporaryDirectory() as d:
    for i in range(25):
        open(os.path.join(d, "snap-20261201-%06d.png" % i), "w").close()
    open(os.path.join(d, "cards.json"), "w").write("{}")
    gone = snap.prune(d)
    left = sorted(f for f in os.listdir(d) if f.startswith("snap-"))
    check("T3a 25 PNGs -> 20 kept", len(left) == 20 and len(gone) == 5)
    check("T3b the oldest went, the newest stayed",
          left[0].endswith("000005.png") and left[-1].endswith("000024.png"))
    check("T3c other files stay", os.path.exists(os.path.join(d, "cards.json")))

# 4. cards: one per check, dedup while open, new one when closed
with tempfile.TemporaryDirectory() as d:
    b = fake_board(d)
    bad = {"block-has-card": ["claude: block has no card under it"], "fits-390": ["x"]}
    made = snap.file_cards(bad, "/s/snap.png", d, b)
    check("T4a two failed checks -> two cards", made == ["block-has-card", "fits-390"] and len(calls(d)) == 2)
    check("T4b card has the ux label in Queued, names check and PNG",
          "--label ux" in calls(d)[0] and "UX check failed: block-has-card" in calls(d)[0]
          and "/s/snap.png" in calls(d)[0])
    made = snap.file_cards(bad, "/s/snap2.png", d, b)
    check("T4c same failure while card open: no second card", made == [] and len(calls(d)) == 2)
    open(os.path.join(d, "rc"), "w").write("3")
    check("T4d board down (is-open 3): no card", snap.file_cards(bad, "/p", d, b) == [])
    open(os.path.join(d, "rc"), "w").write("1")
    made = snap.file_cards({"fits-390": ["x"]}, "/s/snap3.png", d, b)
    check("T4e card closed, still failing: a new card", made == ["fits-390"] and len(calls(d)) == 3)

# 4b. no browser needed: the check's wording regex accepts every text
# the app's now_why() makes and rejects other text (#658)
m = re.search(r"/(\^\[\^:\]\+: .*?\$)/\.test", snap.CHECKS["now-why-line"])
app_spec = importlib.util.spec_from_file_location("app", os.path.join(ROOT, "modules", "comms-app", "serve-comms-app.py"))
app = importlib.util.module_from_spec(app_spec)
app_spec.loader.exec_module(app)
bk = {"name": "claude4", "task": "", "step": "x", "idle": "13:12", "standby": False, "waits": 0}
rt = lambda **k: {7: dict(card=7, worker="claude4", **k)}
made = [app.now_why(7, "claude4", [bk], rt(state="review", pr="u/pull/414", user=False)),
        app.now_why(7, "claude4", [bk], rt(state="review", pr="u/pull/414", user=True)),
        app.now_why(7, "claude4", [bk], rt(state="running", pr="", user=False)),
        app.now_why(7, "claude4", [bk], {})]
check("T4b1 regex found in the check", m is not None)
rx = re.compile(m.group(1)) if m else re.compile("$^")
check("T4b2 all four now_why texts pass the check's regex", all(made) and all(rx.match(t) for t in made))
idle_why = app.now_why(7, "claude4", [dict(bk, why="no cards queued")], {})
check("T4b4 idle with reason passes the regex", idle_why.endswith("(no cards queued)") and rx.match(idle_why))
check("T4b5 empty or open reason fails", not rx.match("claude4: idle since 13:12 ()") and not rx.match("claude4: idle since 13:12 (x"))
check("T4b3 other text fails the regex", not rx.match("claude4: thinking") and not rx.match("claude4: PR x waiting for review"))

# 6. container mode (#653): podman stubbed with PODMAN
import subprocess
check("T6a loopback URL -> host-loopback address",
      snap.container_url("http://127.0.0.1:8080/x") == "http://169.254.1.2:8080/x"
      and snap.container_url("http://localhost/") == "http://169.254.1.2/"
      and snap.container_url("http://[::1]:9/") == "http://169.254.1.2:9/")
check("T6b other hosts stay", snap.container_url("http://203.0.113.5:80/") == "http://203.0.113.5:80/")


def stub_podman(d, exists_rc=0, run_rc=0, result='RESULT {"fits-390": ["x"]}'):
    """Logs args to d/pm.log; `image exists` exits exists_rc; `run`
    writes the PNG into the dir mounted at /out and prints result."""
    p = os.path.join(d, "podman")
    with open(p, "w") as f:
        f.write("""#!/bin/sh
echo "$*" >> "%(d)s/pm.log"
[ "$1 $2" = "image exists" ] && exit %(e)s
out=""; prev=""; last=""
for a in "$@"; do
  case "$prev" in -v) case "$a" in *:/out:*) out=${a%%%%:/out:*};; esac;; esac
  prev=$a; last=$a
done
[ %(r)s = 0 ] && [ -n "$out" ] && printf png > "$out/$(basename "$last")"
echo '%(res)s'
exit %(r)s
""" % {"d": d, "e": exists_rc, "r": run_rc, "res": result})
    os.chmod(p, stat.S_IRWXU)
    return p


def meminfo(d, mb):
    """A fake /proc/meminfo with MemAvailable = mb MB (None: no line)."""
    p = os.path.join(d, "meminfo-%s" % mb)
    with open(p, "w") as f:
        f.write("MemTotal:        8000000 kB\n")
        if mb is not None:
            f.write("MemAvailable:    %d kB\n" % (mb * 1024))
    return p


def run_tool(d, pm, venv, *extra, mem=None):
    env = dict(os.environ, PODMAN=pm, PW_VENV=venv, STATE_DIR=os.path.join(d, "st"),
               SNAP_MEMINFO=mem or meminfo(d, 4000))  # the runner's RAM must not matter
    env.pop("SNAP_LOCAL", None)
    env.pop("SNAP_MIN_MB", None)
    return subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "snap-live-app"),
                           "--force", "--no-cards", "--url", "http://127.0.0.1:8080/", *extra],
                          capture_output=True, text=True, env=env)


with tempfile.TemporaryDirectory() as d:
    venv = os.path.join(d, "venv")
    os.makedirs(os.path.join(venv, "lib", "python3.12", "site-packages", "playwright"))
    r = run_tool(d, stub_podman(d, exists_rc=1), venv)
    check("T6c no image: exit 3, says skipped, no run", r.returncode == 3
          and "skipped: no image" in r.stdout and " run " not in open(os.path.join(d, "pm.log")).read())
    r = run_tool(d, stub_podman(d), os.path.join(d, "novenv"))
    check("T6d no venv: exit 3, says skipped", r.returncode == 3 and "skipped: no Playwright" in r.stdout)
    open(os.path.join(d, "pm.log"), "w").close()
    r = run_tool(d, stub_podman(d), venv)
    log = open(os.path.join(d, "pm.log")).read()
    check("T6e container run: PNG saved, failed check reported, exit 1 (--no-cards)",
          r.returncode == 1 and "FAIL fits-390" in r.stdout and
          len([f for f in os.listdir(os.path.join(d, "st")) if f.startswith("snap-")]) == 1)
    check("T6f run flags: pasta host loopback, no caps, venv ro, URL mapped",
          "--network=pasta:--map-host-loopback,169.254.1.2" in log and "--cap-drop=all" in log
          and "--security-opt=no-new-privileges" in log and "/pw:ro" in log
          and "http://169.254.1.2:8080/" in log and "--rm" in log)
    check("T6l (#906, as #864) runs as the caller, owner of /out",
          "--user %d:%d " % (os.getuid(), os.getgid()) in log)
    # #906 root cause: the two browser tools drifted. Their security and
    # identity flags must stay the same set (network/memory may differ).
    # Whole tokens only: --user-data-dir (in IN_IMAGE) is not --user.
    rx = re.compile(r"(?<!\S)(--(?:cap-[a-z]+|security-opt|userns|user)(?:=[^\s\\]+)?)(?![^\s\\])")
    run_line = [l for l in log.splitlines() if l.startswith("run ")][0]
    mine = set(rx.findall(run_line))
    theirs = set(rx.findall(open(os.path.join(ROOT, "tools", "check-comms-app-browser")).read()))
    check("T6m (#906) same --user/--userns/--cap/--security-opt flags as check-comms-app-browser",
          mine == theirs and "--user" in mine)
    if mine != theirs:
        print("     snap-live-app %s vs check %s" % (sorted(mine), sorted(theirs)))
    check("T6g host loopback URL not passed raw", "http://127.0.0.1:8080/" not in log)
    check("T6j (#863) run is named and time-limited",
          "--name snap-live-app-" in log and "--timeout 300" in log)
    check("T6k (#863) container removed by name after the run",
          any(l.startswith("rm -f snap-live-app-") for l in log.splitlines()))
    r = run_tool(d, stub_podman(d, run_rc=1), venv)
    check("T6h container failure: error, not a silent pass", r.returncode != 0 and r.returncode != 3)
    r = run_tool(d, stub_podman(d, result="RESULT {}"), venv)
    check("T6i no failed checks: exit 0", r.returncode == 0 and "0 check(s) failed" in r.stdout)

    # 7. RAM admission (#868, like check-comms-app-browser #636)
    st = os.path.join(d, "st")
    stamp = os.path.join(st, "last-run")
    os.remove(stamp)
    pngs = len([f for f in os.listdir(st) if f.startswith("snap-")])
    open(os.path.join(d, "pm.log"), "w").close()
    r = run_tool(d, stub_podman(d, result="RESULT {}"), venv, mem=meminfo(d, 799))
    check("T7a 799 MB: exit 3, says the RAM skip",
          r.returncode == 3 and "skipped: MemAvailable 799 MB < 800 MB (RAM admission, #636)" in r.stdout)
    check("T7b low RAM: no podman call at all", open(os.path.join(d, "pm.log")).read() == "")
    check("T7c low RAM: not marked done (no last-run stamp, no PNG)",
          not os.path.exists(stamp)
          and len([f for f in os.listdir(st) if f.startswith("snap-")]) == pngs)
    r = run_tool(d, stub_podman(d, result="RESULT {}"), venv, mem=meminfo(d, None))
    check("T7d no MemAvailable line: counts as low, skipped",
          r.returncode == 3 and "MemAvailable 0 MB" in r.stdout)
    r = run_tool(d, stub_podman(d, result="RESULT {}"), venv, mem=meminfo(d, 800))
    check("T7e exactly 800 MB: runs as before, stamp written",
          r.returncode == 0 and "0 check(s) failed" in r.stdout and os.path.exists(stamp))
    env = dict(os.environ, PODMAN=stub_podman(d, result="RESULT {}"), PW_VENV=venv,
               STATE_DIR=st, SNAP_MEMINFO=meminfo(d, 1500), SNAP_MIN_MB="2000")
    env.pop("SNAP_LOCAL", None)
    r = subprocess.run([sys.executable, "-I", os.path.join(ROOT, "tools", "snap-live-app"),
                        "--force", "--no-cards", "--url", "http://127.0.0.1:8080/"],
                       capture_output=True, text=True, env=env)
    check("T7f SNAP_MIN_MB raises the limit", r.returncode == 3 and "1500 MB < 2000 MB" in r.stdout)

# 5. browser: fake page with one unboxed worker block
CSS = """<style>
[data-w=claude]{background:#eee;border:1px solid #66a}[data-w=claude2]{background:#fee;border:1px solid #a66}
li,.cb{margin:0;padding:4px;font-size:14px;list-style:none}ul{padding:0;margin:0}
</style>"""
def page(extra_block):
    return (CSS + '<h1>t</h1><div id="cstat"></div><ul id="nowl">'
            '<div class="cb" data-w="claude" data-on="1">Manager: x</div><li data-w="claude">#1 card</li>'
            '<div class="cb" data-w="claude2" data-on="1">claude2: y</div><li data-w="claude2">#2 card</li>'
            + extra_block + '</ul>')
def why(text, w="claude2", card=True):
    return ('<div class="wy" data-w="%s">%s</div>' % (w, text)) + ('<li data-w="%s">#3 card</li>' % w if card else "")
try:
    from playwright.sync_api import sync_playwright
except ImportError:
    print("skip browser tests: playwright not installed")
    sync_playwright = None
if sync_playwright:
    with sync_playwright() as pw:
        b = pw.chromium.launch(channel="chrome")
        pg = b.new_page(viewport={"width": 390, "height": 844})
        pg.set_content(page(""))
        check("T5a good page: no check fails", snap.run_checks(pg) == {})
        pg.set_content(page('<div class="cb" data-w="claude5" data-on="1">claude5: z</div>'))
        bad = snap.run_checks(pg)
        check("T5b worker block with no card: block-has-card fails", "block-has-card" in bad)
        check("T5c worker with no color: same-style fails", "same-style" in bad)
        pg.set_content(page('<div class="cb" data-w="claude2" data-on="1" style="width:900px">w</div>'))
        check("T5d too wide: fits-390 fails", "fits-390" in snap.run_checks(pg))
        for t in ("claude2: PR 414 waits for review (idle since 13:12)",
                  "claude2: PR 5 waits for the manager's OK (free for other cards)",
                  "claude2: waiting to start", "claude2: idle since 13:12",
                  "claude2: idle since 20:48 (no cards queued)"):
            pg.set_content(page(why(t)))
            check("T5e good why-line passes: " + t, "now-why-line" not in snap.run_checks(pg))
        pg.set_content(page(why("claude2: thinking hard")))
        check("T5f odd why wording: now-why-line fails", "now-why-line" in snap.run_checks(pg))
        pg.set_content(page(why("claude2: waiting to start", card=False)))
        check("T5g why-line with no card under it: fails", "now-why-line" in snap.run_checks(pg))
        pg.set_content(page(why("claude9: waiting to start", w="claude9")))
        check("T5h why-line with no worker color: fails", "now-why-line" in snap.run_checks(pg))
        pg.set_content(page(why("claude: waiting to start", w="claude2")))
        check("T5i why-line naming another worker: fails", "now-why-line" in snap.run_checks(pg))
        # #932: the Now header counts cards only; why-lines and blocks are not rows
        hdr = lambda c: ('<li class="grp" data-g="Now"><span class="gc">%d</span></li>' % c)
        pg.set_content(page(why("claude2: waiting to start")).replace('<ul id="nowl">', '<ul id="nowl">' + hdr(3)))
        check("T5j Now says 3 with 3 cards + why-line + blocks: counts-match passes",
              "counts-match" not in snap.run_checks(pg))
        pg.set_content(page(why("claude2: waiting to start")).replace('<ul id="nowl">', '<ul id="nowl">' + hdr(4)))
        check("T5k Now says 4 with 3 cards: counts-match fails",
              snap.run_checks(pg).get("counts-match") == ["Now: says 4, shows 3"])
        # #919: rows that arrive late (a slow /api/list)
        late = lambda ms: ('<ul id="list"></ul><script>setTimeout(function(){'
                           'document.getElementById("list").innerHTML="<li>#1 row</li>"},%d)</script>' % ms)
        os.environ["SNAP_LOAD_SECS"] = "3"
        check("T9a SNAP_LOAD_SECS is read", snap.load_secs() == 3)
        pg.set_content(late(800))
        t0 = time.time()
        check("T9b rows after 0.8 s: wait returns true", snap.wait_for_board(pg, 3) is True)
        check("T9c ...and does not wait the whole limit", time.time() - t0 < 2.5)
        check("T9d ...and board-loaded passes", "board-loaded" not in snap.run_checks(pg))
        pg.set_content(late(60000))
        t0 = time.time()
        check("T9e no rows: wait returns false after the limit",
              snap.wait_for_board(pg, 1.5) is False and time.time() - t0 >= 1.4)
        check("T9f ...and board-loaded fails", "board-loaded" in snap.run_checks(pg))
        # #929: a block whose card arrives late settles; one with none still fails
        blk = lambda ms: ('<ul id="nowl"><div class="cb" data-w="claude2" data-on="1">c</div></ul><script>'
                          'setTimeout(function(){var l=document.createElement("li");l.dataset.w="claude2";'
                          'l.textContent="#2";document.getElementById("nowl").appendChild(l)},%d)</script>' % ms)
        pg.set_content(blk(700))
        check("T10a card after 0.7 s: wait_for_blocks true", snap.wait_for_blocks(pg, 3) is True)
        pg.set_content(blk(60000))
        t0 = time.time()
        check("T10b card never comes: false after the limit, check still fails",
              snap.wait_for_blocks(pg, 1.2) is False and time.time() - t0 >= 1.1
              and "block-has-card" in snap.run_checks(pg))
        b.close()  # snap_local starts its own Playwright: not inside this one
    # whole snap_local against a served page: late rows pass, none fails + PNG saved
    import http.server, threading
    class P(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            body = (CSS + late(1000 if self.path == "/late" else 60000)).encode()
            self.send_response(200); self.send_header("Content-Type", "text/html")
            self.end_headers(); self.wfile.write(body)
        def log_message(self, *a): pass
    sv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), P)
    threading.Thread(target=sv.serve_forever, daemon=True).start()
    base = "http://127.0.0.1:%d" % sv.server_address[1]
    os.environ.pop("PW_CDP_URL", None)
    with tempfile.TemporaryDirectory() as td:
        out = snap.snap_local(base + "/late", os.path.join(td, "a.png"))
        check("T9g snap_local: rows after 1 s pass board-loaded", "board-loaded" not in out)
        os.environ["SNAP_LOAD_SECS"] = "1.5"
        out = snap.snap_local(base + "/never", os.path.join(td, "b.png"))
        check("T9h snap_local: no rows -> 'no rows after 1.5 s'",
              out.get("board-loaded", [""])[0] == "no rows after 1.5 s")
        check("T9h2 ...the only card (#942) and it names the skipped checks",
              [k for k in out if not k.startswith("_")] == ["board-loaded"]
              and "not run: board did not load: " in out["board-loaded"][1]
              and "block-has-card" in out["board-loaded"][1]
              and "counts-match" in out["board-loaded"][1])
        check("T9i ...and the PNG is still saved", os.path.getsize(os.path.join(td, "b.png")) > 0)
    sv.shutdown()
    os.environ.pop("SNAP_LOAD_SECS", None)

# 9b. not loaded: one card, page errors folded in (#942)
nl = snap.board_not_loaded(20, ["request failed: /api/list"])
src_tool = open(os.path.join(ROOT, "tools", "snap-live-app")).read()
check("T9w2 snap_local files board_not_loaded when not loaded, runs no checks",
      "bad = board_not_loaded(secs, errs)" in src_tool
      and src_tool.index("bad = run_checks(page)") < src_tool.index("else:  # #942"))
check("T9x not loaded -> only board-loaded", list(nl) == ["board-loaded"])
check("T9y ...page errors folded into it",
      "page error: request failed: /api/list" in nl["board-loaded"])
check("T9z ...no skipped-list entry for board-loaded itself",
      "board-loaded" not in nl["board-loaded"][1].split(": ", 2)[2])
check("T9z2 ...without errors, no page error line",
      len(snap.board_not_loaded(20, [])["board-loaded"]) == 2)

# 9. board wait with a stub page (#919): runs without a browser
class StubPage:
    """Rows appear after `delay` s; wait_for_selector times out like Playwright."""
    def __init__(self, delay):
        self.delay, self.waited = delay, None
    def wait_for_selector(self, sel, state=None, timeout=None):
        self.waited = timeout
        if self.delay is None or self.delay * 1000 > timeout:
            time.sleep(min(timeout, 300) / 1000.0)
            raise TimeoutError("timeout")
        time.sleep(self.delay)
os.environ.pop("SNAP_LOAD_SECS", None)
check("T9s default wait is 20 s", snap.load_secs() == 20)
os.environ["SNAP_LOAD_SECS"] = "7.5"
check("T9t SNAP_LOAD_SECS sets it", snap.load_secs() == 7.5)
os.environ["SNAP_LOAD_SECS"] = "junk"
check("T9u a bad SNAP_LOAD_SECS falls back to 20", snap.load_secs() == 20)
os.environ.pop("SNAP_LOAD_SECS")
sp_ = StubPage(0.2)
check("T9v rows after 0.2 s, limit 2 s: loaded", snap.wait_for_board(sp_, 2) is True and sp_.waited == 2000)
check("T9w no rows (or later than the limit): not loaded",
      snap.wait_for_board(StubPage(None), 0.2) is False and snap.wait_for_board(StubPage(5), 0.2) is False)
src_tool = open(os.path.join(ROOT, "tools", "snap-live-app")).read()
check("T10c snap_local waits for the blocks before the checks", "wait_for_blocks(page)  # #929" in src_tool and src_tool.find("wait_for_blocks(page)") < src_tool.find("bad = run_checks(page)"))
cm = snap.CHECKS["counts-match"]
check("T5s counts-match counts li rows only (#932; browser test: T5j/T5k)",
      "e.tagName === 'LI' && vis(e)" in cm)
check("T9y no fixed 2500 ms pause is left", "wait_for_timeout(2500)" not in src_tool)
check("T9z the limit reaches the container", "SNAP_LOAD_SECS=" in src_tool)

# 8. app address (#882): same BIND/PORT defaults as serve-comms-app.py
import http.server
import socket
import threading
import urllib.request
src = open(os.path.join(ROOT, "modules", "comms-app", "serve-comms-app.py")).read()
sb = re.search(r'^BIND = os\.environ\.get\("BIND", "([^"]+)"\)', src, re.M).group(1)
sp = re.search(r'^PORT = int\(os\.environ\.get\("PORT", "(\d+)"\)\)', src, re.M).group(1)
with tempfile.TemporaryDirectory() as hd:
    old_home = os.environ.get("HOME")
    os.environ["HOME"] = hd
    check("T8a no env file: the server's BIND/PORT defaults, not loopback",
          snap.default_url() == "http://%s:%s/" % (sb, sp) and sb not in snap.LOOPBACK)
    os.makedirs(os.path.join(hd, ".config", "claude-setup"))
    envf = os.path.join(hd, ".config", "claude-setup", "comms-app.env")
    open(envf, "w").write("BIND=192.0.2.7\nPORT=9\n")
    check("T8b env file BIND/PORT win", snap.default_url() == "http://192.0.2.7:9/")
    open(envf, "w").write("BIND=0.0.0.0\n")
    check("T8c listen-everywhere BIND is dialled as loopback",
          snap.default_url() == "http://127.0.0.1:%s/" % sp)
    os.environ["HOME"] = old_home or ""


def host_address():
    """A non-loopback address of this host (None when there is none)."""
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("192.0.2.1", 9))  # no packet sent; picks the route's source
        a = s.getsockname()[0]
        s.close()
        return a if not a.startswith("127.") else None
    except OSError:
        return None


addr = host_address()
if addr:
    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"fake app")

        def log_message(self, *a):
            pass
    srv = http.server.ThreadingHTTPServer((addr, 0), H)  # not on loopback
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    with tempfile.TemporaryDirectory() as hd:
        os.makedirs(os.path.join(hd, ".config", "claude-setup"))
        open(os.path.join(hd, ".config", "claude-setup", "comms-app.env"), "w").write(
            "BIND=%s\nPORT=%d\n" % (addr, srv.server_address[1]))
        os.environ["HOME"] = hd
        u = snap.default_url()
        os.environ["HOME"] = old_home or ""
    check("T8d fake non-loopback server: default URL reaches it",
          u == "http://%s:%d/" % (addr, srv.server_address[1])
          and urllib.request.urlopen(u, timeout=5).read() == b"fake app")
    check("T8e the container is given that address unchanged (routed out, no loopback map)",
          snap.container_url(u) == u)
    srv.shutdown()
else:
    print("skip T8d/T8e: no non-loopback address on this host")

# T11 (#3517): alarm-honest, the chip against the router's tick log
import json
def ticks(d, idle_min, name="t.jsonl"):
    """2 p0-standby workers idle for idle_min, 1 busy worker."""
    p = os.path.join(d, name); t0 = time.time() - idle_min * 60
    with open(p, "w") as f:
        for k in range(int(idle_min) + 1):
            for w, st in (("claude2", "p0-standby"), ("claude3", "p0-standby"), ("claude4", "busy")):
                f.write(json.dumps({"t": t0 + k * 60, "w": w, "state": st}) + "\n")
    return p
def busy(d):
    p = os.path.join(d, "b.jsonl")
    with open(p, "w") as f:
        f.write(json.dumps({"t": time.time() - 900, "w": "claude2", "state": "free"}) + "\n")
        f.write(json.dumps({"t": time.time() - 60, "w": "claude2", "state": "busy"}) + "\n")
    return p
with tempfile.TemporaryDirectory() as d:
    pain = os.path.join(d, "pain"); log = os.path.join(d, "plog")
    open(pain, "w").write('#!/bin/sh\necho "$*" >> "%s"\n' % log); os.chmod(pain, stat.S_IRWXU)
    os.environ["PAIN_CMD"] = pain
    plog = lambda: open(log).read().splitlines() if os.path.exists(log) else []
    i11, i9 = snap.idle_workers(ticks(d, 11), time.time()), snap.idle_workers(ticks(d, 9, "n.jsonl"), time.time())
    check("T11a 2 p0-standby idle 11 min found", i11 == ["claude2", "claude3"])
    r = snap.judge({"_chips": ["Alarm OK"]}, i11)
    check("T11b 'Alarm OK' while idle: alarm-honest fails", "alarm-honest" in r and "_chips" not in r)
    check("T11c one pain-raise call, kind idle_with_work",
          len(plog()) == 1
          and ("--kind", "idle_with_work") in [tuple(plog()[0].split()[i:i + 2]) for i in range(len(plog()[0].split()))])
    check("T11d 'Alarm 1' while idle: passes, no pain", snap.judge({"_chips": ["Alarm 1"]}, i11) == {} and len(plog()) == 1)
    check("T11e 9 min idle: passes", i9 == [] and snap.judge({"_chips": ["Alarm OK"]}, i9) == {})
    check("T11f busy now (free earlier): not idle", snap.idle_workers(busy(d), time.time()) == [])
    now = time.time()
    check("T11g due: idle fixture 1 h after last run",
          snap.is_due(now, now - 3600, False, bool(snap.idle_workers(ticks(d, 11), now))))
    check("T11h not due: all-busy fixture inside 6 h",
          not snap.is_due(now, now - 3600, False, bool(snap.idle_workers(busy(d), now))))
    check("T11i missing tick log: not idle", snap.idle_workers(os.path.join(d, "none"), now) == [])
    del os.environ["PAIN_CMD"]

# T10 (#2332): the container mounts only what it is told to, so every
# local module imported at the top of the script needs its own mount.
_src = open(os.path.join(ROOT, "tools", "snap-live-app")).read()
_mods = re.findall(r"^(?:from|import) (\w+)", _src, re.M)
_local = [m for m in _mods
          if os.path.exists(os.path.join(ROOT, "tools", m + ".py"))]
check("T10a the script imports a local module (test is not vacuous)",
      "tail_error" in _local)
for _m in _local:
    check("T10b container mounts tools/%s.py read-only at /snap" % _m,
          ('os.path.join(HERE, "%s.py") + ":/snap/%s.py:ro,Z"' % (_m, _m)) in _src)

print("%d failed" % len(fails))
sys.exit(1 if fails else 0)
