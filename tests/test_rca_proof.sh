#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4882: check-rca-proof runs each landed RCA's Check: once it is 1 h old; a failing check gives ONE alert per RCA.
# Run: bash tests/test_rca_proof.sh
cd "$(dirname "$0")/.." || exit 1
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
fail=0
no() { ! "$@"; }
t() { local n=$1; shift; if "$@"; then echo "ok - $n"; else echo "FAIL - $n"; fail=1; fi; }
R=$D/repo; mkdir -p "$R/wiki/rca" "$R/tests"
git -C "$R" init -q; git -C "$R" config user.email a@b.c; git -C "$R" config user.name t
page() { printf '# RCA\n\n## System that prevents it\nEnforced by: tools/x\nProof signal: repeats per week: 0\n%s\n\n## Fix\nf\n' "$2" >"$R/wiki/rca/$1"; }
page 0300-fails.md 'Check: bash tests/fail.sh'
page 0301-passes.md 'Check: bash tests/pass.sh'
page 0302-manual.md 'Check: manual a person reads the metric'
page 0303-shell.md 'Check: rm -rf /tmp/nothing'
page 0100-old.md 'Check: bash tests/fail.sh'
printf 'exit 1\n' >"$R/tests/fail.sh"; printf 'exit 0\n' >"$R/tests/pass.sh"
L=1800000000
GIT_COMMITTER_DATE="@$L +0000" GIT_AUTHOR_DATE="@$L +0000" git -C "$R" add -A
GIT_COMMITTER_DATE="@$L +0000" GIT_AUTHOR_DATE="@$L +0000" git -C "$R" commit -qm pages
printf '#!/bin/bash\necho "$@" >>%s/alerts\n' "$D" >"$D/sec"; chmod +x "$D/sec"
run() { SECRETARY_CMD=$D/sec STATE_DIR=$D/st RCA_PROOF_NOW=$1 tools/check-rca-proof ${2:-} "$R" >"$D/out" 2>&1; }
run $((L+1800)); t "younger than 1 h: nothing run" [ ! -e "$D/alerts" ]
run $((L+3700))
t "failing check: one alert" [ "$(grep -c "^add-local" "$D/alerts")" = 1 ]
t "alert names the RCA" grep -q "rca 0300" "$D/alerts"
t "passing check: no alert" no grep -q 0301 "$D/alerts"
t "manual, shell-form and pre-193 pages are not run" no grep -q -E "0302|0303|0100" "$D/out"
run $((L+3700+6*3600))
t "still failing: no second alert (dedup)" [ "$(grep -c "^add-local" "$D/alerts")" = 1 ]
printf 'exit 0\n' >"$R/tests/fail.sh"; run $((L+20*3600))
t "now passes: reported holds" grep -q "0300: holds" "$D/out"
printf 'exit 1\n' >"$R/tests/fail.sh"; run $((L+30*3600))
t "fails again after a pass: alerted again" [ "$(grep -c "^add-local" "$D/alerts")" = 2 ]
run $((L+90*3600)) --dry-run; t "--dry-run writes no alert" [ "$(grep -c "^add-local" "$D/alerts")" = 2 ]
# the real job
j=modules/clock/user-jobs.d/check-rca-proof
t "job is executable and runs the tool" grep -q 'tools/check-rca-proof' "$j"
# 0206's tool, with a fake gh
cat >"$D/gh" <<'G'
#!/bin/bash
echo "[{\"number\":7,\"isDraft\":false,\"createdAt\":\"2027-01-01T00:00:00Z\",\"files\":[{\"path\":\"tools/approve-pr\"}]},{\"number\":8,\"isDraft\":true,\"createdAt\":\"2027-01-01T00:00:00Z\",\"files\":[{\"path\":\"tools/approve-pr\"}]},{\"number\":9,\"isDraft\":false,\"createdAt\":\"2027-01-01T00:00:00Z\",\"files\":[{\"path\":\"README.md\"}]}]"
G
chmod +x "$D/gh"; n=$(date -d 2027-01-01T03:00:00Z +%s)
GH_BIN=$D/gh SCW_NOW=$n tools/check-self-change-wait >"$D/o"; rc=$?; t "old self-change PR: exit 1" [ $rc = 1 ]; t "names #7 only" grep -qx "self-change PRs older than 2 h: #7" "$D/o"
GH_BIN=$D/gh SCW_NOW=$((n-7200)) tools/check-self-change-wait >/dev/null; t "PR under 2 h: exit 0" [ $? = 0 ]
[ $fail = 0 ] && echo PASS; exit $fail
