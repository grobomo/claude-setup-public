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
exp="{\"startable\": 3, \"queued\": 3, \"idle\": [{\"slot\": \"w1\", \"idleSince\": \"$want\"}]}"
chk "idle from ticks" "idle: $out" "$out" = "$exp"
# c-938: router "startable" (P0 rules) wins over queued_ok, and a
# newer lock-held tick (queued_ok 0, no verdict) is skipped.
s2=$t/s2; mkdir -p "$s2"
lk='"state": "error", "why": "lock-held", "queued_ok": 0'
p0='"queued_ok": 86, "startable": 0'
{
  echo "{\"t\": $old, \"w\": \"w1\", \"state\": \"p0-standby\", $p0}"
  echo "{\"t\": $((now-60)), \"w\": \"w1\", \"state\": \"p0-standby\", $p0}"
  echo "{\"t\": $((now-60)), \"w\": \"w2\", \"state\": \"busy\", $p0}"
  echo "{\"t\": $now, \"w\": \"w1\", $lk}"
  echo "{\"t\": $now, \"w\": \"w2\", $lk}"
} >"$s2/router-worker-ticks.jsonl"
out=$(PAIN_STATE_DIR=$s2 "$P/idle-with-work") || bad "c938 rc"
exp="{\"startable\": 0, \"queued\": 86, \"idle\": [{\"slot\": \"w1\", \"idleSince\": \"$want\"}]}"
chk "router startable, lock-held skipped" "c938: $out" "$out" = "$exp"
echo "$out" >"$t/c938.json"
out=$(env -u PAIN_RAISE PAIN_IDLE_FILE="$t/c938.json" "$S/idle-with-work" x)
chk "sensor names startable of queued" "c938 sensor: $out" \
  "$out" = "idle with work: 0 startable of 86 queued, idle w1"
grep '"lock-held"' "$s2/router-worker-ticks.jsonl" >"$s2/only"
mv "$s2/only" "$s2/router-worker-ticks.jsonl"
PAIN_STATE_DIR=$s2 "$P/idle-with-work" >/dev/null
chk "only lock-held rows exit 1" "only lock-held" $? = 1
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

# #3112: unsaved-work default sources, and exit 3 when a source is absent
h=$t/h; mkdir -p "$h/claude-setup"
echo x >"$h/claude-setup/handoff.md"; echo y >"$h/claude-setup/claude-work.log"
touch -d '1 hour ago' "$h/claude-setup/claude-work.log"
unset PAIN_HANDOFF_SRC PAIN_LAST_RUN_SRC PAIN_STATE_DIR
out=$(HOME=$t/nohome XDG_STATE_HOME=$h "$P/unsaved-work"); rc=$?
chk "unsaved default sources" "unsaved default: rc $rc $out" $rc = 0 -a "$(echo "$out" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d["handoff"]["path"][-10:],d["handoff"]["age"],d["last_run"]["age"])')" = "handoff.md 0 2"
echo z >"$t/envh"
out=$(XDG_STATE_HOME=$h PAIN_HANDOFF_SRC=$t/envh "$P/unsaved-work")
case $out in *'"path": "'$t'/envh"'*) ok "unsaved env wins";; *) bad "env wins: $out";; esac
rm "$h/claude-setup/handoff.md"
err=$(XDG_STATE_HOME=$h "$P/unsaved-work" 2>&1 >/dev/null); rc=$?
chk "unsaved no source exit 3" "unsaved rc $rc" $rc = 3
case $err in "no source: "*) [ "$(echo "$err" | wc -l)" = 1 ] && ok "one stderr line" || bad "lines: $err";; *) bad "stderr: $err";; esac
p=unread-attachment
{
  err=$(env -u PAIN_ATTACHMENTS_CMD PAIN_STATE_DIR=$t/none "$P/$p" 2>&1 >/dev/null); rc=$?
  chk "$p no source exit 3" "$p rc $rc" $rc = 3
  case $err in "no source: "*) [ "$(echo "$err" | wc -l)" = 1 ] && ok "$p one stderr line" || bad "$p lines";; *) bad "$p stderr: $err";; esac
}
out=$(PAIN_VERDICTS_CMD='echo {\"verdicts\":[]}' "$P/verdict-invalid"); chk "verdict env used" "verdict env: $out" "$out" = '{"verdicts": []}'

# #3140: verdict-invalid defaults to tools/list-review-verdicts
out=$(env -u PAIN_VERDICTS_CMD REVIEW_DIR=$t/norev "$P/verdict-invalid"); chk "verdict default tool" "verdict default: $out" "$out" = '{"verdicts": []}'

# #3157: state-mismatch defaults to the repo tools (fake tree, never the real board or hub)
tr=$t/tree; mkdir -p "$tr/modules/pain/producers" "$tr/tools"
cp "$P/state-mismatch" "$tr/modules/pain/producers/"; SM=$tr/modules/pain/producers/state-mismatch
fake() { printf '#!/bin/bash\n%s\n' "$2" >"$tr/tools/$1"; chmod +x "$tr/tools/$1"; }
fake print-hub-tasks 'echo "{\"tasks\":[{\"state\":\"ready\"}]}"'
fake board '[ "$1" = cards-json ] && echo "[{\"number\":7,\"status\":\"Now\",\"labels\":[]}]"'
fake list-status-block-cards 'echo 7'
unset PAIN_HUB_TASKS_CMD PAIN_BOARD_CMD PAIN_STATUS_BLOCKS_CMD PAIN_TASK_LINE_CMD
out=$("$SM"); rc=$?
chk "state-mismatch default tools" "sm default: rc $rc $out" $rc = 0 -a "$(echo "$out" | python3 -c 'import json,sys;d=json.load(sys.stdin);print(d["board"]["cards"][0]["card"],d["board"]["cards"][0]["status_block"],d["hub_tasks"]["tasks"][0]["state"])')" = "7 True ready"
out=$(PAIN_BOARD_CMD='echo []' "$SM"); rc=$?
chk "state-mismatch env wins" "sm env: rc $rc $out" $rc = 0 -a "$(echo "$out" | python3 -c 'import json,sys;print(len(json.load(sys.stdin)["board"]["cards"]))')" = 0
out=$(PAIN_BOARD_CMD='' "$SM"); rc=$?
chk "state-mismatch empty env uses default" "sm empty: rc $rc" $rc = 0 -a "$(echo "$out" | grep -c '"card": 7')" = 1
for n in print-hub-tasks board list-status-block-cards; do
  mv "$tr/tools/$n" "$tr/tools/$n.off"
  err=$("$SM" 2>&1 >/dev/null); rc=$?
  chk "state-mismatch $n missing exit 3" "sm rc $rc" $rc = 3 -a "$(echo "$err" | wc -l)" = 1 -a "$err" != "${err#no source: }"
  mv "$tr/tools/$n.off" "$tr/tools/$n"
done

[ $fails = 0 ] && { echo "PASS test_pain_producers_default_sources"; exit 0; }
echo "$fails failed"; exit 1
