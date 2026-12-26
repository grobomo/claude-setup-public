#!/bin/bash
# #3141 (part of #1728): tools/list-inbound-attachments and the
# unread-attachment producer on a fixture. Temp dir only.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
T=$root/tools/list-inbound-attachments P=$root/modules/pain/producers/unread-attachment
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
fails=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; fails=$((fails+1)); }
s=$t/s; mkdir -p "$s"
echo '{"id": "m1", "ts": 100, "attachments": ["a.pdf", "b.png"]}' >"$s/inbound-attachments.jsonl"
echo 'junk' >>"$s/inbound-attachments.jsonl"
echo '{"message": "m1", "attachment": "a.pdf"}' >"$s/opened-attachments.jsonl"
out=$(PAIN_STATE_DIR=$s "$T"); rc=$?
[ $rc = 0 ] && ok "tool rc 0" || bad "tool rc $rc"
echo "$out" | python3 -c 'import json,sys;d=json.load(sys.stdin);assert len(d["messages"])==1 and d["opened"][0]["attachment"]=="a.pdf"' && ok "tool lists both" || bad "tool json: $out"
out=$(PAIN_STATE_DIR=$s "$P"); rc=$?
[ $rc = 0 ] && ok "producer default rc 0" || bad "producer rc $rc"
echo "$out" | python3 -c 'import json,sys;d=json.load(sys.stdin);assert d["messages"] and d["opened"] and d["hours"]==24' && ok "producer output" || bad "producer json: $out"
out=$(PAIN_STATE_DIR=$s PAIN_ATTACHMENTS_CMD="$T" "$P"); [ $? = 0 ] && ok "producer with CMD" || bad "producer CMD"
PAIN_STATE_DIR=$t/none "$T" 2>/dev/null; [ $? = 3 ] && ok "no files exit 3" || bad "no files rc"
PAIN_STATE_DIR=$t/none "$P" 2>/dev/null; [ $? = 3 ] && ok "producer no source exit 3" || bad "producer no source"
mkdir "$t/dir"
PAIN_INBOUND_FILE=$t/dir "$T" 2>/dev/null; [ $? = 1 ] && ok "failed read exit 1" || bad "failed read rc"
PAIN_INBOUND_FILE=$t/dir "$P" 2>/dev/null; [ $? = 1 ] && ok "producer failed read exit 1" || bad "producer failed read"
[ $fails = 0 ] && { echo "PASS test_pain_source_attachments"; exit 0; }
echo "$fails failed"; exit 1
