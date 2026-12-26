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
export NOW=1797422400 CI_REPO=example/ci GH=$T/gh T STATE_DIR=$T/st
cat > "$T/gh" <<'G'
#!/bin/bash
a="$*"
echo "$a" >> "$T/calls"
case $a in
 "api repos/example/ci/actions/runs?status=completed"*) cat "$T/runs.json" ;;
 "run view "*) cat "$T/log$3" 2>/dev/null ;;
 "api repos/example/ci/actions/runs/"*"/jobs"*) i=${a#*runs/}; i=${i%%/*}; echo "{\"jobs\":[{\"id\":${i}0,\"name\":\"slow\",\"conclusion\":\"cancelled\"}]}" ;;
 "api repos/example/ci/check-runs/"*) f=${a#*check-runs/}; f=${f%0/annotations}; cat "$T/ann$f" 2>/dev/null || echo "[]" ;;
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
# cancelled: 60 timeout, 61 timeout at attempt 3, 62 by hand,
# 63 timeout but a newer run exists (not judged), 64 newer success
T1='[{"message":"The job running on runner X has exceeded the maximum execution time of 5 minutes."}]'
for i in 60 61 63; do echo "$T1" > "$T/ann$i"; done
add 60 b60 cancelled 1
add 61 b61 cancelled 3
add 62 b62 cancelled 1
# 65: cancelled by concurrency (a non-timeout annotation)
echo '[{"message":"Canceling since a higher priority waiting request for check-wiki-refs/heads/main exists"}]' > "$T/ann65"
add 65 b65 cancelled 1
add 63 b63 cancelled 1 2026-12-16T11:00:00Z
add 64 b63 success 1 2026-12-16T11:30:00Z
# 70: real quay.io short-read errors (#1729, #1891)
log 70 packages "##[error]docker: short read: expected 69125779 bytes but got 8388608: unexpected EOF"
log 70 e2e "##[error]docker: short read: expected 71922128 bytes but got 67108864: unexpected EOF"
add 70 b70 failure 1
echo "{\"workflow_runs\":[$R]}" > "$T/runs.json"

OUT=$("$S" 2>&1); rc=$?
[ $rc = 0 ] && ok || bad "rc $rc: $OUT"
for i in $(seq 1 $n); do
  grep -qx "run rerun $i --failed --repo example/ci" "$T/calls" \
    && ok || bad "pattern run $i not rerun: $OUT"
done
grep -qx "run rerun 70 --failed --repo example/ci" "$T/calls" \
  && ok || bad "quay short read run 70 not rerun: $OUT"
has real "real: run 50 b50 ci: unit: AssertionError"
has mixed "real: run 51 b51 ci: unit: not ok 3"
has attempt "skip: run 52 b52 ci: attempt 3"
has tmo "rerun: run 60 b60 ci (timeout slow)"
has tmo3 "skip: run 61 b61 ci: attempt 3"
has hand "skip: run 62 b62 ci: cancelled, not a timeout"
has conc "skip: run 65 b65 ci: cancelled, not a timeout"
grep -q '^run rerun 65 ' "$T/calls" && bad "65 reran" || ok
grep -q '^run rerun 60 ' "$T/calls" && ok || bad "60 not rerun"
grep -q '^run rerun 6[123] ' "$T/calls" && bad "61-63 reran" || ok
grep -q 'runs/63/' "$T/calls" && bad "superseded cancel 63 judged" || ok
reruns=$(grep -c '^run rerun' "$T/calls"); reruns=$((reruns-2))
[ "$reruns" = "$n" ] && ok || bad "reruns $reruns, want $n"
grep -q '^run view 53 ' "$T/calls" && bad "superseded run 53 read" || ok
grep -q 'created=%3E%3D2026-12-15T' "$T/calls" && ok || bad "default since"

# second pass: cached verdicts, no log read, no new rerun
: > "$T/calls"
OUT=$("$S" 2>&1)
grep -q '^run view ' "$T/calls" && bad "pass 2 read logs" || ok
grep -q '^run rerun' "$T/calls" && bad "pass 2 reran" || ok
has seen "seen: run 50 b50 ci: real"
# a rerun is a new attempt: read again
python3 -I -c 'import json,sys;p=sys.argv[1];d=json.load(open(p))
for r in d["workflow_runs"]:
    r["run_attempt"] = 2 if r["id"] == 50 else r["run_attempt"]
json.dump(d,open(p,"w"))' "$T/runs.json"
: > "$T/calls"; OUT=$("$S" 2>&1)
grep -c '^run view ' "$T/calls" | grep -qx 1 && grep -q '^run view 50 ' "$T/calls" \
  && ok || bad "new attempt not read once: $(cat "$T/calls")"
# entries older than 48 h are pruned
# (budget 0: nothing re-judged)
NOW=$((NOW+49*3600)) FLAKES_BUDGET=0 "$S" --since 2026-12-15T00:00:00Z >/dev/null 2>&1
grep -q '"50:1"' "$T/st/rerun-network-flakes.json" && bad "not pruned" || ok
# budget 0: no log read, every run "skip: budget"
rm -rf "$T/st"; : > "$T/calls"
OUT=$(FLAKES_BUDGET=0 "$S" 2>&1)
grep -q '^run view ' "$T/calls" && bad "budget 0 read logs" || ok
has budget "skip: budget: run 50 b50 ci"

# --dry-run: prints, no rerun
: > "$T/calls"
OUT=$("$S" --dry-run --since 2026-12-01T00:00:00Z 2>&1)
has dry "rerun (dry): run 1 "
grep -q '^run rerun' "$T/calls" && bad "dry run reran" || ok
grep -q 'created=%3E%3D2026-12-01T00:00:00Z' "$T/calls" && ok || bad "--since"
# one run's log read fails (#3177): skip it, judge the next
rm -rf "$T/st"; : > "$T/calls"; touch "$T/failview"
sed -i 's|^ "run view "\*) |&[ -e "$T/failview" ] \&\& [ "$3" = 50 ] \&\& { echo boom >\&2; exit 1; }; |' "$T/gh"
OUT=$("$S" 2>&1); rc=$?
[ $rc = 0 ] && ok || bad "log fail rc $rc"
has logfail "skip: gh: run 50 b50 ci: gh run view 50 failed: boom"
has logfail-next "real: run 51 "
grep -q '^run rerun 1 ' "$T/calls" && ok || bad "run 1 not rerun"
[ -f "$T/st/rerun-network-flakes.json" ] && ok || bad "no state file"
grep -q '"50:1"' "$T/st/rerun-network-flakes.json" && bad "failed run cached" || ok
grep -q '"1:1"' "$T/st/rerun-network-flakes.json" && ok || bad "next run not cached"
rm -f "$T/failview"
# a failing runs list still exits 1
printf '#!/bin/bash\nexit 1\n' > "$T/gh2"; chmod +x "$T/gh2"
GH=$T/gh2 "$S" >/dev/null 2>&1; [ $? = 1 ] && ok || bad "runs list rc"
# usage
"$S" --bogus >/dev/null 2>&1; [ $? = 2 ] && ok || bad "usage rc"
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
