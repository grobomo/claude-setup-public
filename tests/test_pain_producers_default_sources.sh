#!/bin/bash
# #2316 (part of #1728): with no arguments the idle-with-work and
# guard-refused producers read their real logs in the state dir
# (PAIN_STATE_DIR here): router-worker-ticks.jsonl and
# flow-claims.jsonl. Then fill-pain-inputs with the real producers dir
# fills both, and each sensor reads its file. Temp dir only.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
P=$root/modules/pain/producers S=$root/modules/pain/sensors
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
# chk OK BAD TEST_ARGS...
chk() { if [ "${@:3}" ]; then ok "$1"; else bad "$2"; fi; }
now=$(date +%s) old=$(( $(date +%s) - 3600 ))

# ticks: w1 idle for 1 h (two non-busy rows), w2 busy; 3 startable
st=$t/state; mkdir -p "$st"
{
  echo "{\"t\": $((old-60)), \"w\": \"w1\", \"state\": \"busy\", \"queued_ok\": 3}"
  echo "{\"t\": $old, \"w\": \"w1\", \"state\": \"no-cards\", \"queued_ok\": 3}"
  echo "not json"
  echo "{\"t\": $now, \"w\": \"w1\", \"state\": \"host-busy\", \"queued_ok\": 3}"
  echo "{\"t\": $now, \"w\": \"w2\", \"state\": \"busy\", \"queued_ok\": 3}"
} >"$st/router-worker-ticks.jsonl"
{
  echo "{\"t\": $old, \"outcome\": \"allow\", \"claims\": 1}"
  echo "{\"t\": $now, \"outcome\": \"refuse\", \"claims\": 1}"
} >"$st/flow-claims.jsonl"

out=$(PAIN_STATE_DIR=$st "$P/idle-with-work") || bad "idle-with-work rc"
want=$(date -u -d "@$old" +%FT%TZ)
exp="{\"startable\": 3, \"idle\": [{\"slot\": \"w1\", \"idleSince\": \"$want\"}]}"
chk "idle from ticks" "idle: $out" "$out" = "$exp"
out=$(PAIN_STATE_DIR=$st "$P/guard-refused") || bad "guard rc"
case $out in
  *'"subject": "claim gate", "ts": '$now', "status": "refused"}]}')
    ok "guard from flow-claims";;
  *) bad "guard: $out";;
esac
# default path without PAIN_STATE_DIR: XDG_STATE_HOME/claude-setup
x=$t/xdg; mkdir -p "$x"; ln -s "$st" "$x/claude-setup"
out=$(env -u PAIN_STATE_DIR XDG_STATE_HOME="$x" "$P/guard-refused")
case $out in *refused*) ok "xdg default";; *) bad "xdg: $out";; esac
# missing source -> exit 1
PAIN_STATE_DIR=$t/none "$P/idle-with-work" >/dev/null
chk "no ticks exit 1" "no ticks" $? = 1
PAIN_STATE_DIR=$t/none "$P/guard-refused" >/dev/null
chk "no claims exit 1" "no claims" $? = 1

in=$t/in
out=$(PAIN_STATE_DIR=$st "$root/tools/fill-pain-inputs" \
  --inputs-dir "$in" --producers-dir "$P" 2>&1)
for f in idle-with-work guard-refused; do
  case $out in *"filled $f"*) ok "filled $f";; *) bad "no filled $f";; esac
done
env -u PAIN_RAISE PAIN_IDLE_FILE="$in/idle-with-work" \
  "$S/idle-with-work" x >/dev/null; rc=$?
chk "idle sensor sees w1" "idle sensor rc $rc" $rc = 1
env -u PAIN_RAISE PAIN_GUARD_FILE="$in/guard-refused" \
  "$S/guard-refused" x >/dev/null; rc=$?
chk "guard sensor sees refusal" "guard rc $rc" $rc = 1

[ $fails = 0 ] && { echo "PASS test_pain_producers_default_sources"; exit 0; }
echo "$fails failed"; exit 1
