#!/bin/bash
# Test for tools/emit-stuck-card-lines (#2936): fixture board + PR list.
# One card.stuck line for a stuck card, none for a fresh card, a card with a
# recent PR, a non-Now card; a 2nd run in the same hour adds nothing; a failed
# read exits 1 with no line.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export MASTER_LOG_DIR="$T/ml" MASTER_LOG_JOURNAL=0 STUCK_STATE="$T/state.json"
NOW=1800000000; export STUCK_NOW=$NOW MASTER_LOG_NOW=$NOW
iso() { date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
OLD=$(iso $((NOW-13*3600))); NEW=$(iso $((NOW-2*3600)))
cat >"$T/board" <<EOT
#!/bin/bash
[ "\$1" = cards-json ] || exit 2
[ -e "$T/boardfail" ] && exit 1
cat <<'J'
[{"number":1,"status":"Now","state":"OPEN","updated":"$OLD","title":"stuck"},
 {"number":2,"status":"Now","state":"OPEN","updated":"$NEW","title":"fresh"},
 {"number":3,"status":"Now","state":"OPEN","updated":"$OLD","title":"old card, new PR"},
 {"number":4,"status":"Queued","state":"OPEN","updated":"$OLD","title":"not in Now"}]
J
EOT
chmod +x "$T/board"
printf '[{"number":9,"title":"#3 x","headRefName":"claude6/3-x","updatedAt":"%s"}]\n' "$NEW" >"$T/prs.json"
export BOARD_CMD="$T/board" STUCK_PRS_CMD="cat $T/prs.json"
L="$T/ml/master.jsonl"
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; F=$((F+1)); fi; }
chk "first run exits 0" "python3 -I '$D/tools/emit-stuck-card-lines'"
chk "stuck card 1: one card.stuck line, level 2" \
  "[ \$(grep -c '\"kind\":\"card.stuck\"' '$L') = 1 ] && grep -q '\"level\":2,\"subject\":\"1\"' '$L'"
chk "fresh, new-PR and non-Now cards: no line" "! grep -q '\"subject\":\"[234]\"' '$L'"
chk "2nd run 30 min later (same hour, past the 10 min collapse): still one line" \
  "STUCK_NOW=$((NOW+1800)) MASTER_LOG_NOW=$((NOW+1800)) python3 -I '$D/tools/emit-stuck-card-lines' && [ \$(wc -l <'$L') = 1 ]"
STUCK_NOW=$((NOW+3700)) MASTER_LOG_NOW=$((NOW+3700)) python3 -I "$D/tools/emit-stuck-card-lines"
chk "an hour later (past the repeat window): a new line" "[ \$(wc -l <'$L') = 2 ]"
echo '[]' >"$T/prs.json"
STUCK_NOW=$((NOW+7400)) MASTER_LOG_NOW=$((NOW+7400)) python3 -I "$D/tools/emit-stuck-card-lines"
chk "no PR change: card 3 now stuck too" "grep -q '\"subject\":\"3\"' '$L'"
STUCK_HOURS=100 STUCK_NOW=$((NOW+20000)) MASTER_LOG_NOW=$((NOW+20000)) python3 -I "$D/tools/emit-stuck-card-lines"
chk "STUCK_HOURS override: raised threshold adds nothing" "[ \$(wc -l <'$L') = 4 ]"
touch "$T/boardfail"; n=$(wc -l <"$L")
chk "board read fails: exit 1, no line" \
  "! STUCK_NOW=$((NOW+99999)) python3 -I '$D/tools/emit-stuck-card-lines' 2>/dev/null && [ \$(wc -l <'$L') = $n ]"
# default PR command carries -R REPO from the board config (cwd is no git repo)
rm -f "$T/boardfail"
printf 'REPO=o/board\nPUBLIC_REPO=o/r\n' >"$T/board.env"
printf '#!/bin/bash\necho "$*" >"%s/ghargs"; echo []\n' "$T" >"$T/bin-gh"; chmod +x "$T/bin-gh"; mkdir -p "$T/bin"; mv "$T/bin-gh" "$T/bin/gh"
chk "default PR read passes -R o/r" \
  "(unset STUCK_PRS_CMD; PATH=$T/bin:\$PATH BOARD_CONFIG=$T/board.env STUCK_STATE=$T/s2.json python3 -I '$D/tools/emit-stuck-card-lines' && grep -q -- '-R o/r' $T/ghargs)"
chk "default PR read never uses the board repo" "! grep -q -- 'o/board' $T/ghargs"
printf 'REPO=o/board\n' >"$T/noprs.env"
chk "missing PUBLIC_REPO: exit 1, clear message" \
  "(unset STUCK_PRS_CMD; PATH=$T/bin:\$PATH BOARD_CONFIG=$T/noprs.env STUCK_STATE=$T/s3.json python3 -I '$D/tools/emit-stuck-card-lines' 2>&1 | grep -q 'no PUBLIC_REPO=OWNER/REPO'; [ \${PIPESTATUS[0]} = 1 ])"
# epoch() is UTC in any zone, also in DST (#2943)
chk "epoch is DST-proof (July, US Central)" \
  "[ \$(TZ=America/Chicago python3 -I -c \"import importlib.machinery as m,importlib.util as u;l=m.SourceFileLoader('e','$D/tools/emit-stuck-card-lines');s=u.spec_from_loader('e',l);x=u.module_from_spec(s);l.exec_module(x);print(int(x.epoch('2026-07-01T00:00:00Z')))\") = 1782864000 ]"
echo "passed $P, failed $F"
[ "$F" = 0 ]
