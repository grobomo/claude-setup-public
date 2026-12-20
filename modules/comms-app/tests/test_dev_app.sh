#!/bin/bash
# shellcheck disable=SC2016  # check() evals single-quoted strings on purpose
# Dev copy of the comms app (#1436, #1293 phase 3b): prod and dev run at
# once with their own state dirs; a chat sent on dev stays on dev; the
# "DEV vX.Y.Z+N" banner shows only when COMMS_ENV=dev. No network.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/serve-comms-app.py
T=$(mktemp -d); PIDS=""
trap 'kill $PIDS 2>/dev/null; rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
# shellcheck source=/dev/null
. "$D/tests/lib/free_port.sh"
mkdir -p "$T/prod" "$T/dev" "$T/wmd"
cat > "$T/claude" <<'C'
#!/usr/bin/env python3
import json
print(json.dumps({"result": "ok", "session_id": "11111111-2222-3333-4444-555555555555",
                  "usage": {"input_tokens": 1, "output_tokens": 1}}))
C
chmod +x "$T/claude"
PP=$(free_port); DP=$(free_port)
while [ "$DP" = "$PP" ]; do DP=$(free_port); done
start() { # name port [extra env...]
  local n=$1 p=$2; shift 2
  env COMMS_REPO=o/r BIND=127.0.0.1 PORT="$p" STATE_DIR="$T/$n" RECEPTION_DIR="$T/$n/rec" \
    CLAUDE_BIN="$T/claude" SCOPE_CMD='' WIKI_MD="$T/wmd" SECRETARY=/bin/true BOARD=/bin/true GH=/bin/true \
    PREFETCH_ISSUES=0 WG_PEOPLE_FILE="$T/none" COMMS_PEOPLE='127.0.0.1=user1' "$@" \
    python3 -I "$S" > "$T/$n.log" 2>&1 & PIDS="$PIDS $!"
  for _ in $(seq 30); do curl -s -o /dev/null "http://127.0.0.1:$p/" && break; sleep 0.3; done
}
start prod "$PP"
start dev "$DP" COMMS_ENV=dev
PU=http://127.0.0.1:$PP; DU=http://127.0.0.1:$DP
tok() { curl -s "$1/" | sed -n 's/.*data-token="\([^"]*\)".*/\1/p'; }
PT=$(tok "$PU"); DT=$(tok "$DU")
SID=aaaaaaaa-0000-0000-0000-000000000001
RSID=11111111-2222-3333-4444-555555555555  # the stub claude answers with this session
out=$(curl -s "$DU/")
check "DV1 dev list page has the banner DEV vX+N" '[[ "$out" =~ id=\"devbanner\"[^\>]*\>DEV\ v[0-9][^\<]*\+[0-9]+\< ]]'
out=$(curl -s "$DU/chat")
check "DV2 dev chat page has the banner" '[[ "$out" == *"id=\"devbanner\""* ]]'
out=$(curl -s "$PU/")$(curl -s "$PU/chat")
check "DV3 prod pages have no banner and no leftover placeholder" '[[ "$out" != *devbanner\"* && "$out" != *@DEVBANNER@* ]]'
out=$(curl -s -H 'Content-Type: application/json' -d "{\"text\":\"hello dev\",\"sid\":\"$SID\",\"token\":\"$DT\"}" "$DU/api/chat")
check "DV4 chat sent on dev answers" '[[ "$out" == *"\"reply\""* || "$out" == *ok* ]]'
check "DV5 dev wrote its chat log in its own state dir" 'grep -q "hello dev" "$T/dev/receptionist-chats.jsonl"'
out=$(grep -rl "hello dev" "$T/prod" 2>/dev/null)
check "DV6 prod state dir has no trace of the dev chat" '[ -z "$out" ] && [ ! -e "$T/prod/receptionist-chats.jsonl" ]'
out=$(curl -s "$PU/api/chat/history/$RSID?token=$PT")$(curl -s -H "X-Token: $PT" "$PU/api/chat/history/$RSID")
check "DV7 prod does not show the dev chat" '[[ "$out" != *"hello dev"* ]]'
out=$(curl -s "$DU/api/chat/history/$RSID?token=$DT")$(curl -s -H "X-Token: $DT" "$DU/api/chat/history/$RSID")
check "DV8 dev shows its own chat (the check above can fail)" '[[ "$out" == *"hello dev"* ]]'
out=$(grep -c "comms-app: http" "$T/prod.log")$(grep -c "comms-app: http" "$T/dev.log")
check "DV9 both apps listen at once on different ports" '[ "$out" = 11 ] && [ "$PP" != "$DP" ]'
export U=$D/comms-app-dev.service P=$D/comms-app.service
out=$(grep -h '^Environment=\(PORT\|TLS_PORT\|STATE_DIR\)=' "$U" | sort | tr '\n' ' ')
check "DV10 dev unit sets its own PORT, TLS_PORT, STATE_DIR; prod unit sets none" '[ "$(echo "$out" | wc -w)" = 3 ] && ! grep -q "^Environment=\(PORT\|TLS_PORT\|STATE_DIR\)=" "$P"'
check "DV11 dev unit: own env file, COMMS_ENV=dev, not enabled by default" 'grep -q "^EnvironmentFile=.*comms-app-dev.env" "$U" && grep -q "^Environment=COMMS_ENV=dev" "$U" && ! grep -q "comms-app-dev.env" "$P"'
echo "passed $pass failed $fail"; [ "$fail" = 0 ]
