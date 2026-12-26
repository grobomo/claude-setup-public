#!/bin/bash
# Test for the clock user job render-private-wiki (#2600): every=2 (30 min),
# exact renderer arguments, old unit name in retired-units.d, units gone.
D=$(cd "$(dirname "$0")/.." && pwd)
J=${J:-"$D/modules/clock/user-jobs.d"}
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "manifest: every 2" \
  "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])).get(\"every\")==2 else 1)' '$J/render-private-wiki.json'"
chk "job is executable" "[ -x '$J/render-private-wiki' ]"
chk "args: wiki dir, out dir, --private" \
  "grep -q 'render-wiki-as-html.py\" \"\$R/../wiki\" \"\$HOME/.local/share/claude-setup/wiki-html\" --private \"\$HOME/claude-setup-private/wiki\"' '$J/render-private-wiki'"
chk "renderer exists" "[ -f '$D/modules/wiki-viewer/render-wiki-as-html.py' ]"
chk "retired-units.d has the old unit" "grep -q '^render-private-wiki .*1728' '$D/modules/claude/continuous-work/retired-units.d/render-private-wiki'"
chk "old unit files deleted" "[ ! -e '$D/modules/comms-app/render-private-wiki.timer' ] && [ ! -e '$D/modules/comms-app/render-private-wiki.service' ]"
chk "jobs.py lists it" "CLOCK_JOBS_DIR='$J' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^render-private-wiki'"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/j/user-jobs.d"; cp "$J/render-private-wiki" "$T/j/user-jobs.d/"
printf '#!/bin/sh\nprintf "%%s|" "$@" > %s/argv\n' "$T" > "$T/j/start-detached-job"; chmod +x "$T/j/start-detached-job"
chk "no argument: detached, NAME 600, --run" "bash '$T/j/user-jobs.d/render-private-wiki' && grep -q '^render-private-wiki|600|/bin/bash|.*--run|' '$T/argv'"
chk "manifest: timeout 30" "python3 -I -c 'import json,sys; sys.exit(0 if json.load(open(sys.argv[1])).get(\"timeout\")==30 else 1)' '$J/render-private-wiki.json'"
echo "$P passed, $F failed"; [ "$F" = 0 ]
