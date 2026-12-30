#!/bin/bash
. "$(dirname "$0")/../../../tests/lib/hermetic-header.sh"
# Tests for modules/review-agent/approve-ok-draft (#4223). gh, approve-pr
# and check-protected-paths are fakes: no network.
set -u
D=$(cd "$(dirname "$0")/../../.." && pwd)
R=$D/modules/review-agent/approve-ok-draft
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "$out" | head -5; fail=$((fail+1)); fi; }
H=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
export STATE_DIR=$T/st
A=$STATE_DIR/review-agent
export VERDICTS=$A/verdicts.jsonl APPROVE_PR=$T/approve CHECK_PROTECTED=$T/check GH=$T/gh
export APPROVE_LOG=$T/approve.log
cat >"$T/gh" <<'EOF2'
#!/bin/bash
# fake gh pr view: FAKE_* vars shape the answer
c=SUCCESS; [ -n "${FAKE_CI:-}" ] && c=$FAKE_CI
printf '{"state":"OPEN","headRefOid":"%s","additions":%s,"deletions":0,"files":[{"path":"%s"}],"statusCheckRollup":[{"name":"t","conclusion":"%s"}]}\n' \
  "${FAKE_HEAD:-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa}" "${FAKE_ADD:-10}" "${FAKE_FILE:-x.txt}" "$c"
EOF2
printf '#!/bin/bash\necho "$*" >>"$APPROVE_LOG"\n' >"$T/approve"
printf '#!/bin/bash\nexit ${FAKE_CHECK:-0}\n' >"$T/check"
chmod +x "$T/gh" "$T/approve" "$T/check"
setup() { # N finals, extra row
  rm -rf "$STATE_DIR" "$APPROVE_LOG"; mkdir -p "$A"
  : >"$VERDICTS"
  for i in $(seq 1 "${1:-50}"); do echo "{\"pr\":$((1000+i)),\"head\":\"h$i\",\"draft\":\"ok\",\"final\":\"ok\"}" >>"$VERDICTS"; done
  echo "{\"pr\":7,\"head\":\"$H\",\"why\":\"refused\"}" >"$A/inbox.jsonl"
  echo "{\"pr\":7,\"head\":\"$H\",\"draft\":\"ok\",\"at\":1}" >"$A/drafts.jsonl"
  unset FAKE_CI FAKE_HEAD FAKE_ADD FAKE_FILE FAKE_CHECK
}
run() { out=$("$R" 2>&1); }
calls() { [ -f "$APPROVE_LOG" ] && wc -l <"$APPROVE_LOG" || echo 0; }

setup; run
t "all met: one approve with --head" '[ "$(calls)" = 1 ] && [ "$(cat $APPROVE_LOG)" = "7 --head $H" ]'
run
t "second run does not approve again" '[ "$(calls)" = 1 ]'
setup; export FAKE_CI=FAILURE; run
t "CI red: no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "skip PR 7: CI not green"'
setup; export FAKE_FILE=tools/x; FAKE_CHECK=4; export FAKE_CHECK; run
t "protected path (tier P): no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "protected path"'
setup; export FAKE_CHECK=1; run
t "tier S: no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "tier S"'
setup; export FAKE_ADD=401; run
t "diff over the cap: no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "cap 400"'
setup; touch "$STATE_DIR/STOP-ALL"; run
t "kill switch present: no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "kill switch"'
setup 49; run
t "under 50 finals: no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "49 finals"'
setup; echo '{"pr":5,"head":"z","draft":"ok","final":"changes"}' >>"$VERDICTS"; run
t "overruled ok: no approve" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "overruled"'
setup; echo '{"pr":5,"head":"z","draft":"ok","final":"close"}' >>"$VERDICTS"; run
t "ok then close: no approve" '[ "$(calls)" = 0 ]'
setup; export FAKE_HEAD=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb; run
t "moved head: refused" '[ "$(calls)" = 0 ] && echo "$out" | grep -q "head moved"'
setup; echo "{\"pr\":7,\"head\":\"$H\",\"draft\":\"changes\",\"at\":2}" >>"$A/drafts.jsonl"; run
t "newest draft changes: no approve" '[ "$(calls)" = 0 ]'
setup; : >"$A/inbox.jsonl"; run
t "not queued for the manager: no approve" '[ "$(calls)" = 0 ]'
echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
