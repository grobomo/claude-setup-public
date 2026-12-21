#!/bin/bash
# Tests for tools/finish-deploy-requests (#1166). Fake gh, board and
# secretary; a temp git repo stands in for the clone and origin.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin" "$T/tools" "$T/r/wiki/queue"
cp "$D/tools/finish-deploy-requests" "$D/tools/atomic_write.py" "$D/tools/board_repo.py" "$T/tools/"
cat >"$T/bin/gh" <<EOF2
#!/bin/bash
echo "gh \$*" >>"$T/log"
case "\$2" in
  repos/*/jobs*) cat "$T/jobs.json";;
  repos/*/runs/*) cat "$T/run.json";;
  *) exit 1;;
esac
EOF2
cat >"$T/bin/board" <<EOF2
#!/bin/sh
[ "\$1" = cards-json ] && { cat "$T/cards.json"; exit 0; }
echo "board \$*" >>"$T/log"
EOF2
cat >"$T/bin/sec" <<EOF2
#!/bin/sh
echo "say \$*" >>"$T/log"
EOF2
chmod +x "$T/bin/"* "$T/tools/"*
cd "$T/r" && git init -q . && git config user.email a@b && git config user.name n
cat >wiki/queue/deploy-requests.json <<'J'
[{"kind":"deploy-fleet","apply":true,"card":651},
 {"kind":"deploy-fleet","apply":true,"card":814},
 {"kind":"deploy-fleet","apply":true}]
J
git add . && git commit -qm x && SHA=$(git rev-parse HEAD)
cat >"$T/cards.json" <<'J'
[{"number":651,"status":"Pending approval","state":"OPEN"},
 {"number":814,"status":"Verify","state":"OPEN"}]
J
fail=0
run() { # name, jobs conclusion, run conclusion
  : >"$T/log"
  echo "{\"status\":\"completed\",\"conclusion\":\"$3\",\"head_sha\":\"$SHA\",\"html_url\":\"u\"}" >"$T/run.json"
  echo "{\"jobs\":[{\"name\":\"a\",\"conclusion\":\"success\"},{\"name\":\"b\",\"conclusion\":\"$2\"}]}" >"$T/jobs.json"
  out=$(cd "$T/r" && GH="$T/bin/gh" BOARD="$T/bin/board" SECRETARY="$T/bin/sec" REPO=${BREPO-o/board} BOARD_CONFIG=/dev/null REPO_DIR="$T/r" DEPLOY_REPO=o/p REF=HEAD python3 -I "$T/tools/finish-deploy-requests" 7 ${DRY---dry-run} 2>&1)
}
chk() { if echo "$out$(cat "$T/log")" | grep -q -- "$2"; then echo "ok   $1"; else echo "FAIL $1 :: $out"; fail=1; fi; }
nochk() { if echo "$out$(cat "$T/log")" | grep -q -- "$2"; then echo "FAIL $1 :: $out"; fail=1; else echo "ok   $1"; fi; }
run green success success
chk "green: 651 moves" "#651: move to Verify"
chk "green: card in Verify untouched" "#814: not in Pending approval"
chk "green: retire title" "Retire applied deploy requests: #651 #814"
chk "no card: warning" "request without card skipped"
run bad failure failure
chk "failed job: note" "#651: run not green"
nochk "failed job: no move" "to Verify"
nochk "failed job: no retire" "Retire applied"
DRY='' STATE_DIR=$T/s run live success success
chk "live: board move" "board move 651 Verify"
chk "live: how-to-test comment" "ask: ok|problem"
run bad2 cancelled failure
DRY='' run live2 cancelled failure
chk "live fail: note with run link" "say --as L4 service --no-ask o/board#651"
nochk "live fail: no board move" "board move"
BREPO='' DRY='' run norepo cancelled failure
chk "no repo: skip note" "no board repo"
nochk "no repo: no say" "^say"
echo "FAIL=$fail"; exit $fail
