#!/bin/sh
# check-app-pages.sh [URL] (#528, part of #224): do the todo app's
# pages look broken? Two steps:
#  1. Screenshots: APP_PAGES_SHOT (default
#     take-app-page-shots-offline.sh: a sample-data copy of the app
#     in an offline #187 browser container, #549, decision 0067) is
#     run as `SHOT URL DIR` and must leave PNGs in DIR. Its last
#     output line goes into the OK line (peak RAM, seconds). Exit 3
#     = skipped (no image, low RAM): the check prints that line and
#     exits 0, no Claude is started.
#  2. Judge: claude -p with Haiku and read-only tools, through the
#     sandbox wrapper stage() of daily-reflection (also used by
#     review-rcas). Reply: one line, OK or BROKEN: page + reason.
# Exit 0 only on OK. BROKEN, no reply, an unclear reply, no URL or
# no screenshots -> exit 1; the first output line says why.
# Cost: the claude -p session log (~/.claude/projects) is what the
# usage report reads; the dollar cost also goes to
# HEALTH_STATE/costs.log as "DATE TIME app-pages haiku USD".
# Stop all (#250): STATE_DIR/STOP-ALL exists -> skipped (exit 0),
# no Claude is started.
# URL: $1, else APP_PAGES_URL, else "sample". Test hooks: APP_PAGES_SHOT,
# CLAUDE_BIN or PATH (fake claude), SCOPE_CMD, HEALTH_STATE,
# STATE_DIR.
set -u
here=$(cd "$(dirname "$0")" && pwd)
url=${1:-${APP_PAGES_URL:-sample}}
st=${STATE_DIR:-$HOME/.local/state/claude-setup}
if [ -e "$st/STOP-ALL" ]; then
  echo "skipped: STOP-ALL is on (#250)"; exit 0
fi
d=$(mktemp -d) || exit 1
trap 'rm -rf "$d"' EXIT INT TERM
shot=${APP_PAGES_SHOT:-$here/take-app-page-shots-offline.sh}
# shellcheck disable=SC2086  # SHOT is a command line on purpose
err=$($shot "$url" "$d" 2>&1); rc=$?
err=$(printf '%s\n' "$err" | tail -n 1)
if [ "$rc" = 3 ]; then
  echo "${err:-skipped: no reason given}"; exit 0
fi
n=$(find "$d" -maxdepth 1 -name '*.png' | wc -l)
if [ "$n" -eq 0 ]; then
  echo "app-pages: no screenshots (${err:-no output})"; exit 1
fi
export ROOT="$here/../../../.." OUT="$d" SHOT_LINE="$err" APP_URL="$url"
python3 -I -B -c '
import datetime, importlib.util, os, sys
root, out = os.environ["ROOT"], os.environ["OUT"]
spec = importlib.util.spec_from_file_location("reflection", root
    + "/modules/claude/daily-reflection/run-daily-reflection.py")
reflection = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reflection)
pages = sorted(f for f in os.listdir(out) if f.endswith(".png"))
prompt = ("You check screenshots of a phone web app for breakage. "
    "Read each PNG file in the current folder: " + ", ".join(pages)
    + ". The file name is the page. Broken means: a blank page, "
    "error text (exception, traceback, 404, 500, \"error\"), or "
    "controls that overlap or are cut off. Empty lists are fine. "
    + ("The data is fake sample data: failed jobs, alerts and "
       "other bad news it shows are content, not breakage. "
       if os.environ.get("APP_URL") == "sample" else "")  # #1037
    + "Answer with exactly one line and nothing else: OK, or "
    "BROKEN: PAGE: REASON (the first broken page, reason in under "
    "12 words).")
try:
    text, cost = reflection.stage("haiku", prompt, out, 10, 0.5)
except (RuntimeError, OSError, ValueError) as e:
    print("app-pages: no reply from claude (%s)" % str(e)[:120])
    sys.exit(1)
st = os.environ.get("HEALTH_STATE") or os.path.expanduser(
    "~/.local/state/claude-setup/health-checks")
try:
    os.makedirs(st, exist_ok=True)
    with open(os.path.join(st, "costs.log"), "a") as f:
        f.write("%s app-pages haiku %.4f\n" % (
            datetime.datetime.now().strftime("%F %T"), cost))
except OSError:
    pass  # a cost line is not worth failing the check
line = next((x.strip() for x in (text or "").splitlines() if x.strip()), "")
if line == "OK":
    shot = os.environ.get("SHOT_LINE", "")[:80]
    print("app pages look ok (%d pages, haiku $%.3f%s)" % (
        len(pages), cost, "; shots: " + shot if shot else ""))
    sys.exit(0)
if line.startswith("BROKEN"):
    print("app-pages: " + line[:200]); sys.exit(1)
print("app-pages: unclear reply: " + (line[:120] or "(empty)"))
sys.exit(1)
'
