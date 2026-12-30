#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4277 (RCA 0040 F4): the router assign-step test and the migrate test
# must not write to the real board. HOME is a temp dir with a board.env;
# a fake gh on PATH logs every call and exits 1 on any write. Both tests
# must pass, the standing fake log must show the router asked it, and
# the fake gh must have seen no write.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1)); else echo "FAIL  $1"; echo "      out: ${OUT: -800}"; F=$((F+1)); fi; }
mkdir -p "$T/home/.config/claude-setup" "$T/bin"
printf 'REPO=o/r\nPUBLIC_REPO=o/p\n' >"$T/home/.config/claude-setup/board.env"
cat >"$T/bin/gh" <<'G'
#!/bin/bash
echo "$*" >>"$GH_SEEN"
case "$*" in *"issue create"*|*"issue edit"*|*"label create"*|*"issue comment"*|*"pr create"*|*"api -X"*|*"--method"*) exit 1 ;; esac
exit 0
G
chmod +x "$T/bin/gh"
run() { # run TEST: sandboxed bypass so our HOME and PATH hold
  env HOME="$T/home" PATH="$T/bin:$PATH" GH_SEEN="$T/gh.seen" RUN_LOCAL_TESTS_SANDBOX=1 \
    ROUTE_STANDING_LOG="$T/standing.log" ASSIGN_LABEL_LOG="$T/label.log" bash "$D/tests/$1" 2>&1
}
OUT=$(run test_route_assign_step.sh); rc=$?
chk "N1 route assign-step test passes with a write-refusing gh" '[ $rc = 0 ] && [[ $OUT == *"failed 0"* ]]'
chk "N2 the standing fake was called" 'grep -q "^standing --apply" "$T/standing.log"'
OUT=$(run test_migrate_assign_names.sh); rc=$?
chk "N3 migrate test passes with a write-refusing gh" '[ $rc = 0 ] && [[ $OUT == *"failed 0"* ]]'
chk "N4 the label fake is wired (script exists in the test)" 'grep -q "ASSIGN_LABEL_CMD=" "$D/tests/test_migrate_assign_names.sh"'
chk "N5 the real gh saw no write" '! grep -Eq "issue create|issue edit|label create|issue comment|pr create" "$T/gh.seen" 2>/dev/null'
echo "passed $P failed $F"; [ "$F" = 0 ]
