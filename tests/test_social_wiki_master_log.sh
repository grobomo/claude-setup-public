#!/bin/bash
# Tests the master-log lines of build-today-list.py and render-wiki-as-html.py
# (#2981, part of #1728): success, failure, quiet run, failing writer.
# shellcheck disable=SC2016,SC2034,SC2317  # checks are eval strings
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/modules/social-secretary/build-today-list.py
W=$R/modules/wiki-viewer/render-wiki-as-html.py
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0
L="$T/ml/master.jsonl"
cnt() { [ -f "$L" ] && grep -c "$1" "$L" || echo 0; }
# python3-markdown may be missing on a dev box: use a tiny stand-in then
PYX=(python3 -I)
if ! python3 -I -c 'import markdown' 2>/dev/null; then
  mkdir "$T/stub"
  cat > "$T/stub/markdown.py" <<'PYEOF'
import re
class Markdown:
    def __init__(self, **k): pass
    def convert(self, t):
        return "<p>" + re.sub(r"\[([^]]*)\]\(([^)]*)\)", r'<a href="\2">\1</a>', t) + "</p>"
PYEOF
  PYX=(env "PYTHONPATH=$T/stub" python3)
fi
printf '#!/bin/sh\nexit 3\n' > "$T/bad"; chmod +x "$T/bad"

# --- social-secretary
mkdir "$T/notes" "$T/state"
printf 'name: Ann\nevery_days: 14\n\n## 2026-12-01\nhi\n' > "$T/notes/ann.md"
sec() { NOTES_DIR=$T/notes STATE_DIR=$T/state TODAY=${1:-2026-12-20} python3 -I "$S" >/dev/null 2>&1; }
sec 2026-12-05
chk "social quiet (nobody due): no line" '[ ! -s "$L" ]'
sec 2026-12-20
chk "social built: one level 1 line" '[ "$(cnt social-secretary.built)" = 1 ] && grep social-secretary.built "$L" | grep -q "\"level\":1"'
sec 2026-12-20
chk "social same list again: still one line" '[ "$(cnt social-secretary.built)" = 1 ]'
NOTES_DIR=$T/nope STATE_DIR=$T/state python3 -I "$S" >/dev/null 2>&1; rc=$?
chk "social bad setup: exit 2 and failed level 2" '[ $rc = 2 ] && grep social-secretary.failed "$L" | grep -q "\"level\":2"'
printf 'name: Bo\nevery_days: 7\n' > "$T/notes/bo.md"
NOTES_DIR=$T/notes STATE_DIR=$T/state TODAY=not-a-date python3 -I "$S" >/dev/null 2>&1; rc=$?
chk "social crash before build: still non-zero" '[ $rc != 0 ]'
chmod 500 "$T/state"
sec 2026-12-21; rc=$?
chmod 700 "$T/state"
chk "social build error: a build-failed line" 'grep social-secretary "$L" | grep -q "build failed"'
for m in "$T/missing" "$T/bad"; do
  rm -f "$T/state/today.json"
  MASTER_LOG_CMD=$m NOTES_DIR=$T/notes STATE_DIR=$T/state TODAY=2026-12-20 python3 -I "$S" >/dev/null 2>&1; rc=$?
  chk "social exit 0 with $(basename "$m") writer" '[ $rc = 0 ] && [ -s "$T/state/today.json" ]'
done

# --- wiki-viewer
mkdir "$T/wiki"
printf '# Main\nSee [plan](plan.md).\n' > "$T/wiki/README.md"
printf '# Plan\ntext\n' > "$T/wiki/plan.md"
rm -rf "$T/ml"
"${PYX[@]}" "$W" "$T/wiki" "$T/out" >/dev/null 2>&1; rc=$?
chk "wiki first render: exit 0, one rendered line" '[ $rc = 0 ] && [ "$(cnt wiki-viewer.rendered)" = 1 ] && grep wiki-viewer.rendered "$L" | grep -q "\"level\":1"'
"${PYX[@]}" "$W" "$T/wiki" "$T/out" >/dev/null 2>&1
chk "wiki quiet re-render: no new line" '[ "$(cnt wiki-viewer.rendered)" = 1 ]'
printf '# Plan\n[gone](missing.md)\n' > "$T/wiki/plan.md"
"${PYX[@]}" "$W" "$T/wiki" "$T/out" >/dev/null 2>&1; rc=$?
chk "wiki broken link: exit 1, failed level 2" '[ $rc = 1 ] && grep wiki-viewer.failed "$L" | grep -q "\"level\":2"'
printf '# Plan\ntext\n' > "$T/wiki/plan.md"
printf '# Extra\nx\n' > "$T/wiki/extra.md"
for m in "$T/missing" "$T/bad"; do
  rm -rf "$T/out2"
  MASTER_LOG_CMD=$m "${PYX[@]}" "$W" "$T/wiki" "$T/out2" >/dev/null 2>&1; rc=$?
  chk "wiki exit 0 with $(basename "$m") writer" '[ $rc = 0 ] && [ -f "$T/out2/plan.html" ]'
done
exit $fail
