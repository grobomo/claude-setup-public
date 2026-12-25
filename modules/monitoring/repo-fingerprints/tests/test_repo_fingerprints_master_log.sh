#!/bin/bash
# Master-log lines of check-repo-fingerprints.py (#2976).
# A fake gh gives the repos; the real writer gets level 2,
# a recording fake checks the level 1 call (#3008: the writer drops 0).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
cat > "$T/gh" <<'G'
#!/bin/sh
case "$1" in
repo) [ -f "$GHDIR/listfail" ] && exit 1
  echo '[{"name":"a"},{"name":"b"}]';;
api) case "$3" in *a/git*) cat "$GHDIR/a";; *) echo '[]';; esac;;
esac
G
printf '#!/bin/sh\necho "$@" >> "$GHDIR/calls"\n' > "$T/rec"
printf '#!/bin/sh\nexit 3\n' > "$T/bad"
chmod +x "$T/gh" "$T/rec" "$T/bad"
export GH=$T/gh GHDIR=$T MASTER_LOG_DIR=$T/ml MASTER_LOG_JOURNAL=0
L=$T/ml/master.jsonl B=$T/base.md
ref() { printf '[{"ref":"refs/heads/main","object":{"sha":"%s"}}]' "$1" > "$T/a"; }
run() { unset MASTER_LOG_CMD; [ -n "${1:-}" ] && export MASTER_LOG_CMD=$1
  python3 -I "$D/check-repo-fingerprints.py" O "$B" >/dev/null 2>&1; }
ref 1; python3 -I "$D/check-repo-fingerprints.py" O "$B" --init >/dev/null
run "$T/rec"; rc=$?
chk "clean: exit 0, one check.done level 1 call with count" '[ $rc = 0 ] && [ "$(grep -c "repo-fingerprints check.done 1 check 2 repo" "$T/calls")" = 1 ]'
chk "clean: no mismatch call" '! grep -q repo.mismatch "$T/calls"'
run; chk "clean, real writer: one check.done line, level 1" '[ "$(wc -l < "$L")" = 1 ] && grep -q check.done "$L" && grep -Eq "\"level\": ?1" "$L"'
rm -f "$L"
ref 9; run; rc=$?
chk "mismatch: exit 1, one level 2 line" '[ $rc = 1 ] && [ "$(wc -l < "$L")" = 1 ]'
chk "line: part, kind, level 2, repo" 'grep -q "\"repo-fingerprints\"" "$L" && grep -q repo.mismatch "$L" && grep -Eq "\"level\": ?2" "$L" && grep -q "\"a\"" "$L"'
run "$T/bad"; rc=$?; chk "failing writer: exit still 1" '[ $rc = 1 ]'
run "$T/missing"; rc=$?; chk "missing writer: exit still 1" '[ $rc = 1 ]'
ref 1; run "$T/bad"; rc=$?; chk "clean + failing writer: exit 0" '[ $rc = 0 ]'
run "$T/missing"; rc=$?; chk "clean + missing writer: exit 0 (a crash is 1)" '[ $rc = 0 ]'
rm -f "$L"; touch "$T/listfail"; run; rc=$?
chk "failed check: exit 2, level 2 check.failed" '[ $rc = 2 ] && grep -q check.failed "$L"'
run "$T/bad"; rc=$?; chk "failed + failing writer: exit 2" '[ $rc = 2 ]'
exit $fail
