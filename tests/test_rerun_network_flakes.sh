#!/usr/bin/env bash
# Tests for tools/rerun-network-flakes (#1441): fake gh, no network.
# S=path overrides the tool (mutation checks).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-$HERE/tools/rerun-network-flakes}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0 fail=0
ok() { pass=$((pass+1)); }
bad() { fail=$((fail+1)); echo "FAIL: $1"; }
has() { grep -qF -- "$2" <<<"$OUT" && ok || bad "$1: no '$2' in: $OUT"; }
export NOW=1797422400 CI_REPO=example/ci GH=$T/gh T
cat > "$T/gh" <<'G'
#!/bin/bash
a="$*"
echo "$a" >> "$T/calls"
case $a in
 "api repos/example/ci/actions/runs?status=completed"*) cat "$T/runs.json" ;;
 "run view "*) cat "$T/log$3" 2>/dev/null ;;
 "run rerun "*) ;;
 *) echo "unexpected: $a" >&2; exit 1 ;;
esac
G
chmod +x "$T/gh"
# run ID BRANCH CONCLUSION ATTEMPT [CREATED]
run() { echo "{\"id\":$1,\"head_branch\":\"$2\",\"workflow_id\":7,\"event\":\"pull_request\",\"name\":\"ci\",\"conclusion\":\"$3\",\"run_attempt\":$4,\"created_at\":\"${5:-2026-12-16T12:00:00Z}\"}"; }
# log ID JOB TEXT  (appends one failed-log line)
log() { printf '%s\tstep\t2026-12-16T10:00:00Z %s\n' "$2" "$3" >> "$T/log$1"; }
R=""; n=0
add() { R="$R${R:+,}$(run "$@")"; }
# one run per pattern (ids 1..N), two failed jobs on run 1
while IFS= read -r p; do
  case $p in ''|'#'*) continue ;; esac
  n=$((n+1))
  text=$(sed -E 's/\\\(/(/g; s/\\\)/)/g; s/\\b//g; s/\\\././g; s/\.\*/ 1 /g' <<<"$p")
  log $n build "##[error]$text"
  add $n b$n failure 1
done < "$HERE/tools/network-flake-patterns.txt"
log 1 lint "##[error]early EOF"
# 50: real failure; 51: network + real job; 52: network at attempt 3
log 50 unit "##[error]AssertionError: expected 2 got 3"
add 50 b50 failure 1
log 51 build "##[error]bad pack header"
log 51 unit "not ok 3 - parses config"
add 51 b51 failure 1
log 52 build "##[error]early EOF"
add 52 b52 failure 3
# 53: old network failure, newer success on same branch -> ignored
log 53 build "##[error]early EOF"
add 53 b53 failure 1 2026-12-16T11:00:00Z
add 54 b53 success 1 2026-12-16T11:30:00Z
echo "{\"workflow_runs\":[$R]}" > "$T/runs.json"

OUT=$("$S" 2>&1); rc=$?
[ $rc = 0 ] && ok || bad "rc $rc: $OUT"
for i in $(seq 1 $n); do
  grep -qx "run rerun $i --failed --repo example/ci" "$T/calls" \
    && ok || bad "pattern run $i not rerun: $OUT"
done
has real "real: run 50 b50 ci: unit: AssertionError"
has mixed "real: run 51 b51 ci: unit: not ok 3"
has attempt "skip: run 52 b52 ci: attempt 3"
reruns=$(grep -c '^run rerun' "$T/calls")
[ "$reruns" = "$n" ] && ok || bad "reruns $reruns, want $n"
grep -q '^run view 53 ' "$T/calls" && bad "superseded run 53 read" || ok
grep -q 'created=%3E%3D2026-12-15T' "$T/calls" && ok || bad "default since"

# --dry-run: prints, no rerun
: > "$T/calls"
OUT=$("$S" --dry-run --since 2026-12-01T00:00:00Z 2>&1)
has dry "rerun (dry): run 1 "
grep -q '^run rerun' "$T/calls" && bad "dry run reran" || ok
grep -q 'created=%3E%3D2026-12-01T00:00:00Z' "$T/calls" && ok || bad "--since"
# usage
"$S" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok || bad "usage rc"
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
