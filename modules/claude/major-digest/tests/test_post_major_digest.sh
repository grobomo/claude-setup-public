#!/bin/bash
# Tests for tools/post-major-digest and major_digest_rules (#1153).
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
R=$(cd "$HERE/../../../.." && pwd)
P=$R/tools/post-major-digest
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
S=$T/state; mkdir -p "$S"
# fixture git repo: one old decision, one new decision, one other file
G=$T/g; mkdir -p "$G/wiki/decisions"
git -C "$G" init -q -b main
git -C "$G" config user.email a@b; git -C "$G" config user.name t
echo x > "$G/wiki/decisions/0001-old-one.md"; echo x > "$G/wiki/decisions/README.md"
git -C "$G" add -A
GIT_AUTHOR_DATE="2026-12-10T10:00:00Z" GIT_COMMITTER_DATE="2026-12-10T10:00:00Z" git -C "$G" commit -qm old
echo x > "$G/wiki/decisions/0002-new-thing.md"; echo y > "$G/wiki/other.md"
git -C "$G" add -A
GIT_AUTHOR_DATE="2026-12-16T10:00:00Z" GIT_COMMITTER_DATE="2026-12-16T10:00:00Z" git -C "$G" commit -qm new
# fixture board (cards-json) and fake tools
cat > "$T/board" <<'X'
#!/bin/sh
[ -n "${BOARD_FAIL:-}" ] && { echo "boom" >&2; exit 1; }
cat <<J
[{"number":5,"status":"Pending approval","title":"Approve the thing","labels":[]},
 {"number":6,"status":"Done","title":"User card done","labels":[]},
 {"number":7,"status":"Done","title":"Worker card","labels":["worker-ok"]},
 {"number":8,"status":"Queued","title":"Routine","labels":[]},
 {"number":20,"status":"Done","title":"d verdict","labels":["deploy"],"updated":"2026-12-16T10:00:00Z"},
 {"number":21,"status":"Queued","title":"d fix","labels":["deploy","worker-ok"],"updated":"2026-12-16T11:00:00Z"},
 {"number":22,"status":"Queued","title":"d l4","labels":["deploy","manager"],"updated":"2026-12-16T11:00:00Z"},
 {"number":23,"status":"Queued","title":"d old","labels":["deploy","worker-ok"],"updated":"2026-12-10T11:00:00Z"}]
J
X
cat > "$T/gh" <<'X'
#!/bin/sh
[ "$1" = pr ] && { echo '[{"createdAt":"2026-12-16T09:00:00Z"},{"createdAt":"2026-12-01T09:00:00Z"}]'; exit 0; }
echo '[{"conclusion":"failure","createdAt":"2026-12-16T12:00:00Z","url":"https://ci.example/1","displayTitle":"bad merge"}]'
X
cat > "$T/secretary" <<'X'
#!/bin/sh
printf '%s\n' "$@" > "$SAY_OUT"
X
chmod +x "$T/board" "$T/gh" "$T/secretary"
echo '{"card":9}' > "$S/P0"
echo "deploy broke at step 3" > "$S/deploy-alarm.txt"
mkdir -p "$S/sudo-audits"; echo "STEP 2 FAILED (exit 1): x" > "$S/sudo-audits/a.md"
echo '{"time":1800000000,"visudo_ok":true,"errors":[]}' > "$T/scan.json"
echo '{"seen":{"claude2:hung:5":{"first":1797400000}}}' > "$S/worker-alarm.json"
# 2026-12-16 18:00 CT = 2026-12-17 00:00 UTC = 1797465600
NOW=1797465600
E="STATE_DIR=$S DIGEST_NOW=$NOW DIGEST_GIT_DIR=$G DIGEST_REF=main BOARD_CMD=$T/board GH_CMD=$T/gh GUARD_SCAN=$T/scan.json PUBLIC_REPO=o/pub REPO=o/board BOARD_CONFIG=/nonexistent SECRETARY_CMD=$T/secretary SAY_OUT=$T/say"
touch -d "2026-12-16 12:00" "$S/deploy-alarm.txt" "$S/sudo-audits/a.md"
echo '{"last":1797400000,"board":{"5":"Queued","6":"Verify","7":"Queued","20":"Done"},"p0":null}' > "$S/major-digest.json"
out=$(env $E "$P" --dry-run)
want="Digest 18:00 CT (since 23:46 CT)
deploy agent: 1 verdicts, 1 flips, 1 fix cards, 1 to L4

**Needs you** (1)
- o/board#5 Approve the thing

**Outages** (5)
- deploy alarm: deploy broke at step 3
- a.md gsu run failed: STEP 2 FAILED (exit 1): x
- https://ci.example/1 CI red on main: bad merge
- worker alarm: claude2:hung:5
- o/board#9 P0 opened

**Decisions** (1)
- wiki/decisions/0002-new-thing.md 0002 new thing

**Shipped** (1)
- o/board#6 User card done"
check "1 fixture -> exact digest text" '[ "$out" = "$want" ]'
[ "$out" = "$want" ] || { echo "--- got"; echo "$out"; }
check "1b no line over 80 chars" '! echo "$out" | awk "length>80" | grep -q .'
# empty window
rm -f "$S/deploy-alarm.txt" "$S/worker-alarm.json" "$S/P0"; rm -rf "$S/sudo-audits"
echo '{"last":1797440000,"board":{"5":"Pending approval","6":"Done","7":"Done","8":"Queued","20":"Done"},"p0":null}' > "$S/major-digest.json"
printf "#!/bin/sh\necho []\n" > "$T/gh0"; chmod +x "$T/gh0"
E2="$E DIGEST_NOW=1797440100 GH_CMD=$T/gh0"
out=$(env $E2 "$P" --dry-run 2>&1); echo "$out" | head -5 >/dev/null
check "2 empty window -> Quiet line (CT)" '[[ "$out" == *"Quiet: nothing major since 10:53 CT"* ]]'
out=$(env $E2 DIGEST_NOW=1797640100 "$P" --dry-run 2>&1)
check "2b zero activity in 24 h -> idle line" '[[ "$out" == *"deploy agent: idle"* ]]'
# unreadable source
out=$(env $E BOARD_FAIL=1 "$P" --dry-run)
check "3a unreadable board -> no deploy line, no crash" '[[ "$out" != *"deploy agent:"* ]]'
check "3 unreadable board -> could not read line" '[[ "$out" == *"- could not read board (boom)"* ]]'
out=$(env $E GUARD_SCAN=$T/none.json "$P" --dry-run)
check "3b unreadable guard scan -> could not read" '[[ "$out" == *"could not read security guard scan"* ]]'
# 3c (#1192) one scan fixture per finding kind -> one guard line naming it
N=1797440100; OK='"time":1797440000,"visudo_ok":true'
gcase() {  # name, scan json, text the guard line must name
  echo "$2" > "$T/g.json"
  out=$(env $E DIGEST_NOW=$N GUARD_SCAN=$T/g.json "$P" --dry-run)
  want=$3
  check "3c $1 -> guard line" '[ "$(echo "$out" | grep -c "security guard")" -eq 1 ] && [[ "$out" == *"$want"* ]]'
}
gcase "stale scan" '{"time":1797400000,"visudo_ok":true}' "root-scan-stale"
gcase "visudo false" '{"time":1797440000,"visudo_ok":false}' "visudo -c failed"
gcase "bad sudoers" '{'"$OK"',"sudoers":{"/etc/sudoers.d/x":{"bad":"world-writable","mode":"666","owner":"u"}}}' "world-writable"
gcase "sbin_bad" '{'"$OK"',"sbin_bad":["evil-link"]}' "evil-link"
gcase "audit hits" '{'"$OK"',"audit":{"count":2,"by":[{"auid":"u","exe":"/bin/vi","n":2}]}}' "audited change"
gcase "scan errors" '{'"$OK"',"errors":["cannot read x"]}' "scan errors"
echo '{'"$OK"',"errors":[]}' > "$T/g.json"
out=$(env $E DIGEST_NOW=$N GUARD_SCAN=$T/g.json "$P" --dry-run)
check "3c clean scan -> no guard line" '[[ "$out" != *"security guard"* ]]'
# DST: same wall-clock 08:00 CT in summer (CDT) and winter (CST)
echo '{"last":1782907200}' > "$S/major-digest.json"   # 2026-07-01 12:00 UTC
out=$(env $E DIGEST_NOW=1782950400 "$P" --dry-run 2>&1 | head -1)
check "4a summer: 12:00 UTC is 07:00 CT" '[[ "$out" == "Digest 07:00 CT (since 07:00 CT)"* || "$out" == *"since 07:00 CT"* ]]'
echo '{"last":1796205600}' > "$S/major-digest.json"   # 2026-12-02 10:00 UTC
out=$(env $E DIGEST_NOW=1796228400 "$P" --dry-run 2>&1 | head -1)
check "4b winter: 10:00 UTC is 04:00 CT" '[[ "$out" == *"since 04:00 CT"* ]]'
# real post: writes state; missed run covers the whole gap
echo '{"last":1797292800}' > "$S/major-digest.json"   # 2 days before NOW
rm -f "$S/major-digest-issue"; echo 42 > "$S/major-digest-issue"
env $E "$P"; rc=$?
check "5 post: exit 0, say to board issue, state saved" '[ $rc -eq 0 ] && grep -q "^o/board#42$" "$T/say" && grep -q "\"last\": $NOW" "$S/major-digest.json" && [ -s "$S/major-digest-ok" ]'
check "5b missed run: window starts at the last success" 'grep -q "since 18:00 CT" "$T/say" && grep -q "0002 new thing" "$T/say"'
# failed post: state not advanced
echo '{"last":1797292800}' > "$S/major-digest.json"
printf '#!/bin/sh\nexit 1\n' > "$T/secretary"
env $E "$P" 2>/dev/null; rc=$?; : "$rc"
check "6 failed post: exit 1, last unchanged" '[ $rc -eq 1 ] && grep -q 1797292800 "$S/major-digest.json"'
# #1348: Digest issue is parked once; a missing board does not stop the post
cat > "$T/board2" <<'X'
#!/bin/sh
[ "$1" = move ] && echo "$2 $3" >> "$MOVES"
exit 0
X
chmod +x "$T/board2"
printf '#!/bin/sh\nexit 0\n' > "$T/secretary"
echo '{"last":1797292800}' > "$S/major-digest.json"
rm -f "$S/major-digest-parked"; : > "$T/moves"
E3="$E BOARD_CMD=$T/board2 MOVES=$T/moves"
env $E3 "$P" 2>/dev/null; env $E3 "$P" 2>/dev/null
check "9 park: one move to Parked, not repeated" '[ "$(cat $T/moves)" = "42 Parked" ] && [ "$(cat $S/major-digest-parked)" = 42 ]'
rm -f "$S/major-digest-parked"
env $E BOARD_CMD=$T/nope "$P" 2>/dev/null; rc=$?
check "9b missing board: post works, retry later" '[ $rc -eq 0 ] && [ ! -e "$S/major-digest-parked" ]'
# rule table
check "7 routine kinds are not major" 'python3 -I -c "import sys; sys.path.insert(0,\"$R/tools\"); import major_digest_rules as r; sys.exit(0 if not r.is_major(\"worker_pr\") and not r.is_major(\"zzz\") and r.is_major(\"decision\") else 1)"'
# timer text
check "8 job in weekly-report: 08 and 18 Chicago (#1864)" 'python3 -I "$R/modules/claude/weekly-report/run-weekly-report.py" --list | grep -q "^major-digest.(.America/Chicago., None, \[8, 18\])"'
if command -v systemd-analyze >/dev/null; then
  check "8b timer expression is valid" 'systemd-analyze calendar "*-*-* 08,18:00:00 America/Chicago" >/dev/null'
fi
[ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
