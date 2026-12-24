#!/bin/bash
# shellcheck disable=SC2034  # out is read inside chk eval strings
# Test for tools/spike-claude-p-in-unit (#2718) with stub systemd-run and claude.
D=$(cd "$(dirname "$0")/.." && pwd)
S=$D/tools/spike-claude-p-in-unit
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; F=$((F+1)); fi; }
# stub claude: answers OK unless CL_MODE=nologin
cat >"$T/claude" <<'X'
#!/bin/sh
[ "$CL_MODE" = nologin ] && { echo "Not logged in - Please run /login"; exit 1; }
echo OK
X
# stub systemd-run: logs its args; unit answer by SR_MODE (ok|nologin|nobus)
cat >"$T/sdrun" <<'X'
#!/bin/sh
echo "$*" >>"$SR_LOG"
case $SR_MODE in
  nobus) echo "Failed to connect to user scope bus"; exit 1 ;;
  nologin) echo "Not logged in - Please run /login"; echo "Memory peak: 9M (swap: 0B)"; exit 1 ;;
  *) echo OK; echo "Memory peak: 42.5M (swap: 0B)"; exit 0 ;;
esac
X
chmod +x "$T/claude" "$T/sdrun"
run() { SYSTEMD_RUN=$T/sdrun CLAUDE_BIN=$T/claude SR_LOG=$T/log "$@"; }
rm -f "$T/log"
out=$(run env SR_MODE=ok CL_MODE=ok "$S" --mem 2G --workdir /tmp 2>&1); rc=$?
chk "ok: exit 0" "[ $rc = 0 ]"
chk "ok: reports login FOUND" "echo \"\$out\" | grep -q 'login: FOUND'"
chk "ok: reports peak 42.5M" "echo \"\$out\" | grep -q 'memory peak: 42.5M'"
chk "ok: uses --user, MemoryMax, WorkingDirectory" \
  "grep -q -- '--user.*MemoryMax=2G.*WorkingDirectory=/tmp' '$T/log'"
chk "plan: sudo systemd-run printed" "echo \"\$out\" | grep -q '^sudo systemd-run'"
chk "plan: includes -p User=" "echo \"\$out\" | grep -q -- '-p User='"
rm -f "$T/log"
run env SR_MODE=ok "$S" --plan >/dev/null 2>&1; rc=$?
chk "--plan: exit 0, runs nothing" "[ $rc = 0 ] && [ ! -e '$T/log' ]"
out=$(run env SR_MODE=nologin CL_MODE=ok "$S" 2>&1); rc=$?
chk "unit lost login: exit 1" "[ $rc = 1 ]"
chk "unit lost login: says NOT FOUND" "echo \"\$out\" | grep -q 'login: NOT FOUND'"
out=$(run env SR_MODE=nologin CL_MODE=nologin "$S" 2>&1); rc=$?
chk "no login in shell either: exit 3 not testable" "[ $rc = 3 ] && echo \"\$out\" | grep -q 'NOT TESTABLE'"
run env SR_MODE=nobus CL_MODE=ok "$S" >/dev/null 2>&1; rc=$?
chk "no user bus: exit 2" "[ $rc = 2 ]"
run env SR_MODE=ok "$S" --bogus >/dev/null 2>&1; rc=$?
chk "bad option: exit 2" "[ $rc = 2 ]"
# a stub sudo first on PATH must never be called
printf '#!/bin/sh\necho called >>"%s/sudo.log"\n' "$T" >"$T/sudo"; chmod +x "$T/sudo"
PATH=$T:$PATH run env SR_MODE=ok CL_MODE=ok "$S" >/dev/null 2>&1
chk "tool never calls sudo" "[ ! -e '$T/sudo.log' ]"
echo "$P passed, $F failed"; [ "$F" = 0 ]
