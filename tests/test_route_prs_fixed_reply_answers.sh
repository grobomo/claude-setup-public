#!/bin/bash
# shellcheck disable=SC2016,SC2034,SC2154,SC1091
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4754: an owner "Fixed" reply after a send-back answers it even with
# only merge commits after it; merge-only alone or a stranger's reply
# does not (#1541 kept).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RP=${RP:-$D/tools/route-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
cat >"$T/gh" <<'EOF2'
#!/bin/bash
case $1 in
  api) case "$3" in
    */issues/5/comments*)
      echo '{"login":"me","body":"<!-- manager: changes -->","at":"2026-12-24T10:00:00Z","sha":""}'
      [ -n "${REPLY_BY:-}" ] && echo "{\"login\":\"$REPLY_BY\",\"body\":\"Fixed: body edited\",\"at\":\"2026-12-24T11:00:00Z\",\"sha\":\"\"}" ;;
    */pulls/5/commits*)
      echo '{"d":"2026-12-24T09:00:00Z","m":false}'
      echo '{"d":"2026-12-24T12:00:00Z","m":true}' ;;
  esac; exit 0 ;;
  pr) ;; *) exit 0 ;;
esac
row='{"number":5,"state":"OPEN","url":"u/5","mergeable":"MERGEABLE","headRefName":"claude3/9-x","headRefOid":"abc","mergedAt":null,"body":"","statusCheckRollup":[]}'
if [ "$2" = view ]; then echo "$row"; else echo "[$row]"; fi
EOF2
chmod +x "$T/gh"
run() { rm -rf "$T/st"; REPLY_BY=$1 ROUTE_DB=$T/none.db GH=$T/gh BOARD_CONFIG=$T/board.env \
  STATE_DIR=$T/st ROUTE_OWNER=me ROUTE_PRS_CACHE_TTL=0 "$RP" claude3 9; }
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; exit 1; fi; }
o=$(run me)
chk "owner Fixed reply + merge-only commits: answered" 'echo "$o" | grep -q "\"changes\": false"'
o=$(run "")
chk "merge-only, no reply: still sent back" 'echo "$o" | grep -q "\"changes\": true"'
o=$(run stranger)
chk "Fixed from non-owner: not answered" 'echo "$o" | grep -q "\"changes\": true"'
