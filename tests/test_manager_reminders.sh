#!/bin/bash
# Offline test for tools/file-manager-reminders (#1678): fixture clock,
# shellcheck disable=SC2034  # n is read inside an eval string
# fake board. S=path overrides the tool (mutation checks).
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/file-manager-reminders"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      log: $(cat "$T/log" 2>/dev/null)"; F=$((F+1)); fi; }
mkdir -p "$T/cfg"
printf 'one\n- [ ] check A\n' >"$T/cfg/one.md"
printf 'flow-review\tevery 4h :17\t%s\n' "$T/cfg/one.md" >"$T/conf"
printf 'bad\tevery 4h :00\t%s\n' "$T/cfg/one.md" >>"$T/conf"
printf '{"t":1,"refused":0}\n{"t":2,"refused":7}\n' >"$T/flow.jsonl"
# fake board: add -> "Queued: #N", records body; is-open reads $T/open/N
mkdir "$T/open"; echo 100 >"$T/seq"
cat >"$T/board" <<B
#!/bin/bash
if [ "\$1" = add ]; then n=\$((\$(cat "$T/seq")+1)); echo \$n >"$T/seq"; touch "$T/open/\$n"
  echo "ADD \$*" >>"$T/adds"; cp "\$5" "$T/body.\$n"; echo "Queued: #\$n \$3"
elif [ "\$1" = is-open ]; then [ -e "$T/open/\$2" ] && exit 0; exit 1; fi
B
chmod +x "$T/board"
export BOARD_CMD=$T/board REMINDERS_CONF=$T/conf REMINDERS_STATE=$T/st.json \
  REMINDERS_LOG=$T/log FLOW_FILE=$T/flow.jsonl
tick() { REMINDERS_NOW=$1 python3 -I "$S" >/dev/null 2>&1; }
cnt() { [ -f "$T/adds" ] && wc -l <"$T/adds" || echo 0; }
tick 2026-12-20T08:20:00
chk "past a due time (08:17) files exactly one card" '[ "$(cnt)" = 1 ]'
chk "card is Queued with the manager label" 'grep -q "add Queued .*--label manager" "$T/adds"'
chk "body has checklist and the latest flow row" 'grep -q "check A" "$T/body.101" && grep -q "\"refused\":7" "$T/body.101" && ! grep -q "\"t\":1," "$T/body.101"'
chk "log has a FILED line" 'grep -q "FILED flow-review due 2026-12-20T08:17Z: card #101" "$T/log"'
chk "minute :00 is refused, logged, files nothing" 'grep -q "ERROR bad" "$T/log"'
tick 2026-12-20T08:30:00
chk "second tick, same slot: nothing" '[ "$(cnt)" = 1 ]'
tick 2026-12-20T12:20:00
chk "next slot with the card still open: no pile-up" '[ "$(cnt)" = 1 ] && grep -q "SKIP flow-review due 2026-12-20T12:17Z" "$T/log"'
tick 2026-12-20T12:40:00
chk "still open, same slot again: no second SKIP/card" '[ "$(cnt)" = 1 ] && [ "$(grep -c SKIP "$T/log")" = 1 ]'
rm "$T/open/101"
tick 2026-12-20T12:50:00
chk "closed, but its slot was already skipped: nothing" '[ "$(cnt)" = 1 ]'
tick 2026-12-20T16:18:00
chk "after close, the next due time files again" '[ "$(cnt)" = 2 ]'
rm "$T/open/102"
tick 2026-12-21T04:00:00
chk "slots missed (16:17, 20:17, 00:17): one card for the latest files exactly one" '[ "$(cnt)" = 3 ] && grep -q "due 2026-12-21T00:17Z" "$T/log"'
tick 2026-12-21T04:05:00
chk "log has one FILED line per card" '[ "$(grep -c FILED "$T/log")" = 3 ]'
# daily schedule in CST: 08:17 CST = 14:17Z
printf 'pr-audit\tdaily 08:17 CST\t%s\n' "$T/cfg/one.md" >"$T/conf"
tick 2026-12-21T14:10:00; n=$(cnt); rm -f "$T"/open/*
tick 2026-12-21T14:20:00
chk "daily CST: not due at 14:10Z, due at 14:20Z" '[ "$(cnt)" = $((n+1)) ] && grep -q "FILED pr-audit due 2026-12-21T14:17Z" "$T/log"'
# is-open failure line names the board error (#3172)
E=$(mktemp -d); trap 'rm -rf "$E"' EXIT
printf 'flow-review\tevery 4h :17\t%s\n' "$T/cfg/one.md" >"$E/conf"
echo '{"flow-review":{"card":7,"due":"2026-12-20T08:17Z"}}' >"$E/st.json"
printf '#!/bin/bash\n[ "$1" = add ] && echo ADD >>%s/adds\n%s\nexit 3\n' "$E" 'echo "gh: HTTP 502" >&2' >"$E/board"
chmod +x "$E/board"
etick() { BOARD_CMD=$E/board REMINDERS_CONF=$E/conf REMINDERS_STATE=$E/st.json REMINDERS_LOG=$E/log FLOW_FILE=$T/flow.jsonl REMINDERS_NOW=2026-12-20T16:20:00 python3 -I "$S" >/dev/null 2>&1; }
etick
chk "is-open fails: line has rc 3, board error, no card" 'grep -q "(rc 3), retry next tick: gh: HTTP 502$" "$E/log" && [ ! -e "$E/adds" ]'
printf '#!/bin/bash\nexit 3\n' >"$E/board"; rm "$E/log"
etick
chk "is-open fails with no output: the old line" 'grep -q "(rc 3), retry next tick$" "$E/log"'
echo "$P passed, $F failed"; [ "$F" = 0 ]
