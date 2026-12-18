#!/usr/bin/env bash
# Live desk prompt static checks and the restage stub run (#1330).
cd "$(dirname "$0")/.." || exit 1
pass=0 fail=0
ok() { echo "PASS  $1"; pass=$((pass+1)); }
no() { echo "FAIL  $1"; fail=$((fail+1)); }
P=tools/live-desk-prompt.md
for t in '## Reply rules' '## Quick-fix rule' '## Pass to the manager' \
  'tools/desk-quickfix restage-gsu' 'tools/approval-queue queue-ask' \
  'stage_plan' 'under 5' 'desk-urgent' 'passing to the manager now' \
  'tools/secretary say'; do
  if grep -qF -- "$t" "$P"; then ok "prompt has: $t"; else no "prompt lacks: $t"; fi
done
if LC_ALL=C grep -q '[^ -~]' "$P"; then no "prompt not ASCII"; else ok "prompt is ASCII"; fi
if grep -q 'sudo' "$P" && grep -qF 'never uses sudo' "$P"
then ok "prompt says restage never uses sudo"; else no "prompt lacks the no-sudo line"; fi
# the real default command is the one the prompt names
if grep -qF 'tools/approval-queue queue-ask' tools/desk-quickfix
then ok "default restage command is approval-queue queue-ask"
else no "default restage command differs from the prompt"; fi
if python3 -I tools/approval-queue --help 2>/dev/null | grep -q 'queue-ask'
then ok "approval-queue still has queue-ask"; else no "approval-queue lost queue-ask"; fi
# stub run
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
printf '#!/usr/bin/env bash\necho "called $*" >> "%s/log"\n' "$d" > "$d/stub"
chmod +x "$d/stub"
DESK_RESTAGE_CMD="$d/stub queue-ask" tools/desk-quickfix restage-gsu
if [ "$(cat "$d/log" 2>/dev/null)" = "called queue-ask" ]
then ok "restage the gsu plan calls the restage command once"
else no "stub not called right: $(cat "$d/log" 2>/dev/null)"; fi
if tools/desk-quickfix bogus 2>/dev/null; then no "unknown fix accepted"; else ok "unknown fix refused"; fi
echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
