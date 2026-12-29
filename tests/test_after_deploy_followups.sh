#!/bin/bash
# Offline tests for tools/after-deploy (#3945). A temp git repo is main;
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# the secretary is a fake that logs. S=path overrides the script (mutation).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/after-deploy"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      items: $(cat "$T/items" 2>/dev/null)"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
R=$T/live; git init -q -b main "$R"; git -C "$R" commit -q --allow-empty -m base
OLD=$(git -C "$R" rev-parse HEAD)
git -C "$R" commit -q --allow-empty -m "#1 card (#201)"
git -C "$R" commit -q --allow-empty -m "#2 mentions (#301) in text (#202)"
NEW=$(git -C "$R" rev-parse HEAD)
printf '#!/bin/sh\necho "$*" >>"%s/items"\n' "$T" >"$T/sec"; chmod +x "$T/sec"
export STATE_DIR=$T/state REPO=$R SECRETARY_CMD=$T/sec
n() { [ -f "$T/items" ] && wc -l <"$T/items" || echo 0; }

"$S" add 201 "remove X from the env file" >/dev/null
"$S" add 999 "not deployed yet" >/dev/null
"$S" add 301 "only mentioned, not merged" >/dev/null
chk "list shows all three pending" '[ "$("$S" list | wc -l)" = 3 ]'
"$S" notify "$OLD" "$NEW"
chk "deployed PR gives exactly one item" '[ "$(n)" = 1 ] && grep -q "add-local alert .*201.*remove X" "$T/items"'
chk "not-deployed and only-mentioned PRs give none" '! grep -q "999\|301" "$T/items"'
"$S" notify "$OLD" "$NEW"
chk "second notify gives none" '[ "$(n)" = 1 ]'
chk "list shows only the two pending" '[ "$("$S" list | wc -l)" = 2 ] && ! "$S" list | grep -q 201'
printf '#!/bin/sh\nexit 1\n' >"$T/bad"; chmod +x "$T/bad"
"$S" add 202 "retry me" >/dev/null
SECRETARY_CMD=$T/bad "$S" notify "$OLD" "$NEW" 2>/dev/null
chk "failed secretary keeps it pending" '"$S" list | grep -q 202'
"$S" notify "$OLD" "$NEW"
chk "retry then sends once" '[ "$(n)" = 2 ] && ! "$S" list | grep -q 202'
# session facts
F1=$(STATE_DIR=$STATE_DIR AFTER_DEPLOY_CMD=$S PACE_CMD='' MEMHOGS_CMD='' FLEET_BUSY_CMD='' GROUP_STATUS_CMD='' SESSION_HEADLESS=0 PROJECT_DIR=$T sh "$D/modules/claude/continuous-work/show-session-facts.sh" </dev/null 2>&1)
chk "session facts list pending" 'printf "%s" "$F1" | grep -q "Follow-ups waiting for a deploy: 2" && printf "%s" "$F1" | grep -q "PR 999: not deployed"'
echo "$P passed, $F failed"; [ "$F" = 0 ]
