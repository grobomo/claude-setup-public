#!/bin/bash
# Test (#3973): weekly-file-organizer files one card per listed project on Saturday only, claude-setup-public first.
R=$(cd "$(dirname "$0")/.." && pwd)
j=$R/modules/clock/user-jobs.d/weekly-file-organizer
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cat >"$T/inv.md" <<'M'
| Project | Where | Purpose |
|---|---|---|
| ssh-key-login-setup | x | y |
| claude-setup-public | x | y |
| claude-comms | x | y |
- **role-agents** (module, not a row)
M
printf '#!/bin/bash\necho "$1" >>%s/cards\n' "$T" >"$T/add"
chmod +x "$T/add"
run() { FO_DOW=$1 FO_PROJECTS=$T/inv.md FO_BOARD=$T/add bash "$j" >/dev/null 2>&1; }
for d in 1 2 3 4 5 7; do run $d; done
[ ! -e "$T/cards" ] && ok "no cards Sunday to Friday" || no "filed on a weekday"
run 6; rc=$?
[ $rc = 0 ] && ok "Saturday exits 0" || no "Saturday exit $rc"
[ "$(grep -c '^Organize files: ' "$T/cards")" = 3 ] && ok "one card per project (3)" || no "card count: $(cat "$T/cards")"
head -1 "$T/cards" | grep -q 'claude-setup-public' && ok "claude-setup-public first" || no "order: $(head -1 "$T/cards")"
grep -q 'role-agents\|Project' "$T/cards" && no "non-row or header got a card" || ok "header and non-rows skipped"
rm -f "$T/cards"
: >"$T/empty.md"
FO_DOW=6 FO_PROJECTS=$T/empty.md FO_BOARD=$T/add bash "$j" >/dev/null 2>&1 && no "empty inventory exit 0" || ok "empty inventory fails loudly"
[ $fail = 0 ] && echo PASS || echo FAILED
exit $fail
