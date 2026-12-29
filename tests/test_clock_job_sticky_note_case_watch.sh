#!/bin/bash
# Test (#4017): the sticky-note-case-watch clock job. With a fake gh and
# post command: a linked note is answered and posted once; a second run
# posts nothing; an unlinked note posts nothing until it is linked;
# machine comments are skipped; a broken notes chain exits 1.
D=$(cd "$(dirname "$0")/.." && pwd)
J=$D/modules/clock/user-jobs.d/sticky-note-case-watch
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; F=$((F+1)); fi; }
nc() { python3 -I -c "import sys; sys.path.insert(0, '$D/modules/comms-app'); import notes_chain as n; $1"; }
export STATE_DIR=$T/st GH_CMD=$T/gh NOTE_POST_CMD=$T/post
mkdir -p "$STATE_DIR"
# fake gh: comments of case N come from $T/case-N.json
printf '#!/bin/sh\ncat "%s/case-$3.json" 2>/dev/null || exit 1\n' "$T" >"$T/gh"
printf '#!/bin/sh\necho "$*" >>"%s/posts"\n' "$T" >"$T/post"
chmod +x "$T/gh" "$T/post"
posts() { [ -f "$T/posts" ] && wc -l <"$T/posts" || echo 0; }
run() { "$J" >"$T/out" 2>"$T/err"; }
chk "job executable, line 2 header" "[ -x '$J' ] && sed -n 2p '$J' | grep -q '^# Clock user job (#'"
chk "manifest: every 1" "python3 -I -c 'import json,sys; sys.exit(json.load(open(sys.argv[1]))[\"every\"]!=1)' '$J.json'"
chk "listed by jobs.py" "CLOCK_JOBS_DIR='$D/modules/clock/user-jobs.d' python3 -I '$D/modules/clock/jobs.py' --list-jobs | grep -q '^sticky-note-case-watch'"
chk "no notes file: exit 0, no post" "run && [ \"\$(posts)\" = 0 ]"
a=$(nc "print(n.add('$STATE_DIR', 'Backup done?'))")
b=$(nc "print(n.add('$STATE_DIR', 'Deploy when?'))")
nc "n.link_case('$STATE_DIR', $a, 501)"
cat >"$T/case-501.json" <<'J2'
{"comments": [
 {"body": "old", "createdAt": "2000-01-01T00:00:00Z", "author": {"login": "u"}},
 {"body": "[L4 router] status", "createdAt": "2099-01-01T00:00:00Z", "author": {"login": "u"}},
 {"body": "Yes, at noon.", "createdAt": "2099-01-01T00:00:01Z", "author": {"login": "u"}}]}
J2
cp "$T/case-501.json" "$T/case-502.json"
chk "first run: exit 0, one post for the linked note" \
  "run && [ \"\$(posts)\" = 1 ] && grep -qx '$a 501 Yes, at noon.' '$T/posts'"
chk "answer written on the note" \
  "nc \"x={m['id']: m for m in n.notes('$STATE_DIR')}[$a]; assert x['status']=='answered' and x['answer']=='Yes, at noon.'\""
chk "second run posts nothing" "run && [ \"\$(posts)\" = 1 ]"
nc "n.link_case('$STATE_DIR', $b, 502)"
chk "unlinked note posts once it is linked" "run && [ \"\$(posts)\" = 2 ] && grep -q '^$b 502 ' '$T/posts'"
c=$(nc "print(n.add('$STATE_DIR', 'Gone?'))")
nc "n.link_case('$STATE_DIR', $c, 999)"
chk "unreadable case: exit 0, stderr line, no post" "run && [ \"\$(posts)\" = 2 ] && grep -q '#999 unreadable' '$T/err'"
unset NOTE_POST_CMD; d=$(nc "print(n.add('$STATE_DIR', 'Again?'))")
nc "n.link_case('$STATE_DIR', $d, 501)"
chk "no NOTE_POST_CMD: one stdout line" "run && grep -qx 'note $d answered from #501: Yes, at noon.' '$T/out'"
echo junk >>"$STATE_DIR/$(nc 'print(n.NAME)')"
chk "broken chain: exit 1" "! run"
echo "$P passed, $F failed"; [ "$F" = 0 ]
