#!/bin/sh
# Tests for checks/take-app-page-shots-offline.sh and
# checks/capture-pages-over-cdp.py (#549): a fake podman and a fake
# DevTools page. No container, no browser.
# Usage: sh modules/monitoring/health-checks/tests/test_take_app_page_shots_offline.sh
set -eu
D=$(cd "$(dirname "$0")/.." && pwd)
S=${SHOT:-$D/checks/take-app-page-shots-offline.sh}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
mkdir -p "$T/out"
# fake podman: `image exists` fails if $T/noimage; `run` saves its
# args and the /src copy's listing, writes a PNG into the /out
# mount and prints what the container would ($T/runfail: fail).
cat > "$T/podman" <<SH
#!/bin/sh
case "\$1" in
image) [ ! -e "$T/noimage" ] ;;
run) printf '%s\n' "\$@" > "$T/args"
  for a in "\$@"; do case "\$a" in
    *:/src:*) s=\${a%%:/src:*}; ls -A "\$s" > "$T/src.ls"
      echo "\$s" > "$T/src.path" ;;
    *:/out:*) o=\${a%%:/out:*} ;;
  esac; done
  if [ -e "$T/runfail" ]; then
    echo "screenshot failed: no page target"; echo "server log:"
    echo "GET / 200"; exit 2
  fi
  : > "\$o/list.png"; echo "7 pages, peak RAM 312 MB" ;;
*) exit 9 ;;
esac
SH
chmod +x "$T/podman"
printf 'MemTotal: 2400000 kB\nMemAvailable: 1500000 kB\n' > "$T/mem"
export PODMAN="$T/podman" MEMINFO="$T/mem"
fails=0
t() { # name want_rc want_text [args...]
  n=$1 rc_want=$2 want=$3; shift 3
  set +e; out=$("$S" "$@" 2>&1); rc=$?; set -e
  if [ "$rc" = "$rc_want" ] && printf %s "$out" | grep -q -- "$want"
  then echo "ok   $n"
  else echo "FAIL $n (rc=$rc): $out"; fails=$((fails+1)); fi
}
ok() {
  if [ "$2" ]; then echo "ok   $1"
  else echo "FAIL $1"; fails=$((fails+1)); fi
}
t "1 ok -> rc 0, pages + RAM + seconds" 0 \
  "^7 pages, peak RAM 312 MB, [0-9]* s$" sample "$T/out"
ok "1b PNG left in DIR" "$([ -e "$T/out/list.png" ] && echo y)"
for f in --network=none --memory=600m --cap-drop=all \
  --security-opt=no-new-privileges --userns=keep-id --rm \
  --log-driver=none; do
  ok "1c run has $f" "$(grep -x -- "$f" "$T/args")"
done
ok "1c2 --user is the caller uid:gid (#864)" \
  "$(grep -x -A1 -- --user "$T/args" | grep -x "$(id -u):$(id -g)")"
ok "1d repo copy read-only" "$(grep -x '.*:/src:ro,Z' "$T/args")"
ok "1e image" "$(grep -x localhost/claude-browser "$T/args")"
ok "1f sample app script" \
  "$(grep -x /src/modules/comms-app/tests/take-screenshots.sh "$T/args")"
ok "1g CDP shot command" "$(grep 'SHOTS_CMD=python3 -I .*capture-pages-over-cdp.py' "$T/args")"
ok "1h copy has the repo, no .git" \
  "$(grep -x modules "$T/src.ls" && ! grep -x .git "$T/src.ls" && echo y)"
ok "1i copy removed after" "$([ ! -e "$(cat "$T/src.path")" ] && echo y)"
t "2 live URL refused" 2 "must be 'sample'" http://127.0.0.1:8080 "$T/out"
t "3 usage" 2 "usage" sample
: > "$T/noimage"; rm -f "$T/args"
t "4 no image -> skipped, rc 3" 3 "^skipped: no image localhost/claude-browser" sample "$T/out"
ok "4b not run" "$([ ! -e "$T/args" ] && echo y)"
rm "$T/noimage"
printf 'MemAvailable: 700000 kB\n' > "$T/mem"
t "5 low RAM -> skipped, rc 3" 3 "^skipped: MemAvailable 683 MB < 800 MB" sample "$T/out"
ok "5b not run" "$([ ! -e "$T/args" ] && echo y)"
APP_PAGES_MIN_MB=600 t "5c limit from APP_PAGES_MIN_MB" 0 "7 pages" sample "$T/out"
printf 'MemAvailable: 1500000 kB\n' > "$T/mem"; : > "$T/runfail"
t "6 failure -> rc 2, the shot line (not the server log)" 2 \
  "^container rc 2 after [0-9]* s: screenshot failed: no page target$" sample "$T/out"
rm "$T/runfail"

# capture-pages-over-cdp.py with a fake page and a fake Chromium
python3 -I - "$D/checks/capture-pages-over-cdp.py" "$T" <<'PY' || fails=$((fails+1))
import base64, importlib.util, io, os, sys, contextlib
spec = importlib.util.spec_from_file_location("c", sys.argv[1])
c = importlib.util.module_from_spec(spec); spec.loader.exec_module(c)
t, bad = sys.argv[2], 0
# Private temp dir: count only this test's Chromium profiles (#1142).
import tempfile
tempfile.tempdir = os.path.join(t, "tmp"); os.mkdir(tempfile.tempdir)
def profiles():
    return [n for n in os.listdir(tempfile.tempdir) if n.startswith("chrome-")]
def check(name, cond):
    global bad
    print(("ok   " if cond else "FAIL ") + name); bad += not cond
class Proc:
    stopped = False
    def terminate(s): s.stopped = True
    def wait(s, timeout=None): pass
class Page:
    def __init__(s, fail=None): s.calls, s.fail = [], fail
    def call(s, m, **p):
        s.calls.append((m, p))
        if m == s.fail: raise RuntimeError("boom\nmore")
        if m == "Page.captureScreenshot":
            return {"data": base64.b64encode(b"PNG").decode()}
        return {}
    loading = 0  # js says "Flow: loading" this many times
    def js(s, e):
        s.calls.append(("js", e))
        if "Flow: loading" in e and s.loading > 0:
            s.loading -= 1; return True
os.environ["SETTLE"] = "0"
os.environ["FLOW_WAIT"] = "0"
out = os.path.join(t, "cdp"); os.makedirs(out)
page, proc = Page(), Proc()
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    rc = c.main(["x", "http://127.0.0.1:5/", out],
                page_fn=lambda: page, start=lambda d: proc)
check("c1 rc 0", rc == 0)
check("c2 one PNG per page", sorted(os.listdir(out)) ==
      sorted(n + ".png" for n in c.PAGES))
check("c3 PNG bytes", open(os.path.join(out, "chat.png"), "rb").read() == b"PNG")
check("c4 phone viewport first", page.calls[0] == (
    "Emulation.setDeviceMetricsOverride", dict(width=390, height=844,
    deviceScaleFactor=1, mobile=True)))
navs = [p["url"] for m, p in page.calls if m == "Page.navigate"]
check("c5 every page, no double slash",
      navs[:2] == ["http://127.0.0.1:5/", "http://127.0.0.1:5/chat"]
      and len(navs) == len(c.PAGES))
check("c6 Chromium stopped", proc.stopped)
check("c6b profile dir removed", profiles() == [])
check("c7 last line", buf.getvalue().strip().splitlines()[-1]
      .startswith("7 pages, peak RAM "))
page = Page(); page.loading = 2
with contextlib.redirect_stdout(io.StringIO()):
    rc = c.main(["x", "http://h", out], page_fn=lambda: page,
                start=lambda d: Proc())
navs = [p["url"] for m, p in page.calls if m == "Page.navigate"]
check("c7b loading -> reloaded, then ok",
      rc == 0 and len(navs) == len(c.PAGES) + 2)
page = Page(); page.loading = 99
with contextlib.redirect_stdout(io.StringIO()):
    rc = c.main(["x", "http://h", out], page_fn=lambda: page,
                start=lambda d: Proc())
navs = [p["url"] for m, p in page.calls if m == "Page.navigate"]
check("c7c stuck loading -> gives up",
      rc == 0 and len(navs) == len(c.PAGES) * (1 + c.FLOW_TRIES))
page, proc, buf = Page("Page.captureScreenshot"), Proc(), io.StringIO()
with contextlib.redirect_stdout(buf):
    rc = c.main(["x", "http://h", out], page_fn=lambda: page,
                start=lambda d: proc)
check("c8 error -> rc 2, one line",
      rc == 2 and buf.getvalue() == "screenshot failed: boom\n")
check("c9 Chromium stopped on error", proc.stopped)
check("c9b profile dir removed on error", profiles() == [])
p = os.path.join(t, "peak"); open(p, "w").write(str(300 * 2**20))
check("c10 peak from cgroup", c.peak_mb(p) == "300 MB")
check("c11 no cgroup file", c.peak_mb(p + "x") == "unknown")
sys.exit(1 if bad else 0)
PY
echo "$fails failed"
[ "$fails" = 0 ]
