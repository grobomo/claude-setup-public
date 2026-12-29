#!/usr/bin/env bash
# #3926: snap-live-app writes live frames via live_session (stub browser).
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
ck() { if [ "$2" = "$3" ]; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1: got '$2' want '$3'"; fail=$((fail+1)); fi; }
mkdir -p "$T/site/playwright"
: > "$T/site/playwright/__init__.py"
cat > "$T/site/playwright/sync_api.py" <<'P'
import os
class _Any:
    def __getattr__(self, n):
        return lambda *a, **k: self
    def __enter__(self): return self
    def __exit__(self, *a): return False
class Page(_Any):
    def screenshot(self, path=None, **k):
        if os.environ.get("STUB_RAISE"):
            raise RuntimeError("stub snap failure")
        open(path, "wb").write(b"\xff\xd8JPEG" if k.get("type") == "jpeg" else b"PNG")
    def evaluate(self, js): return []
    def goto(self, u): pass
class Ctx(_Any):
    def new_page(self): return Page()
class Browser(_Any):
    def new_context(self, **k): return Ctx()
class Chromium(_Any):
    def launch(self, **k): return Browser()
class PW(_Any):
    chromium = Chromium()
def sync_playwright(): return PW()
P
run() { # extra env...; sets RC
  rm -rf "$T/live" "$T/state"; mkdir -p "$T/state"
  env HOME="$T" XDG_STATE_HOME="$T/state" LIVE_SESSIONS_DIR="$T/live" \
    SNAP_LOCAL=1 PW_SITE="$T/site" SNAP_LOAD_SECS=0 "$@" \
    python3 -I -c 'import atexit, runpy, sys
atexit.register = lambda *a, **k: None  # only an explicit end() counts
sys.argv = sys.argv[1:]
sys.exit(runpy.run_path(sys.argv[0], run_name="__main__"))' \
    "$ROOT/tools/snap-live-app" --force --no-cards \
    --url http://127.0.0.1:9/ >"$T/out" 2>&1
  RC=$?
}
meta() { python3 -I -c 'import json,sys,glob
f=glob.glob(sys.argv[1]+"/live/*/meta.json")
print(len(f), json.load(open(f[0])).get("ended") if f else "-")' "$T"; }
run X=1; base=$RC
ck "one session, ended" "$(meta)" "1 True"
ck "live.jpg is the jpeg" "$(head -c2 "$T"/live/*/live.jpg | od -An -tx1 | tr -d ' ')" ffd8
ck "jpg twin removed" "$(find "$T/state" -name '*.jpg' | wc -l)" 0
run STUB_RAISE=1
ck "raising snap still ends session" "$(meta)" "1 True"
run LIVE_SESSIONS_DIR=/proc/nope/x; r=$RC
run X=1
ck "broken helper keeps exit code" "$r" "$base"
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
