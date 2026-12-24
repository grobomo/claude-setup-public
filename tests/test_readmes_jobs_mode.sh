#!/bin/bash
# shellcheck disable=SC2015 # ok/no always return 0
# #2567: mode "jobs" of tests/test_readmes_name_their_parts.sh.
# A fixture clone (ROOT): a job whose line 2 lacks the head
# fails; a new job with a good head and no README bullet
# passes; the real tree passes.
here=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
t=tests/test_readmes_name_their_parts.sh
fail=0
ok() { echo "ok: $1"; }
no() { echo "FAIL: $1"; fail=1; }
bash "$here/$t" >/dev/null && ok "real tree" || no "real tree"
# Tiny fixture: only the user-jobs dir, in its own git repo.
J=$T/r/modules/clock/user-jobs.d
mkdir -p "$J" && cp "$here"/modules/clock/user-jobs.d/* "$J/"
git -C "$T/r" init -q && git -C "$T/r" add -A || exit 1
run() {
  ROOT=$T/r ONLY=modules/clock/user-jobs.d/README.md \
    bash "$here/$t"
}
run >/dev/null && ok "fixture copy" || no "fixture copy"
printf '#!/bin/bash\n# Clock user job (#1): say hi.\n' >"$J/new-job"
echo '{"every": 1, "timeout": 5}' >"$J/new-job.json"
git -C "$T/r" add -A modules/clock
run >/dev/null && ok "new job, no bullet" ||
  no "new job, no bullet"
printf '#!/bin/bash\n# says hi\n' >"$J/new-job"
out=$(run) && no "bad head passed" || {
  grep -q 'new-job: line 2' <<<"$out" &&
    ok "bad head fails" || no "bad head: $out"; }
printf '#!/bin/bash\n# Clock user job (#1): \n' >"$J/new-job"
run >/dev/null && no "empty head passed" ||
  ok "empty head fails"
rm "$J/new-job"
out=$(run) && no "missing job passed" || {
  grep -q 'has no job .*new-job$' <<<"$out" &&
    ok "missing job fails" || no "missing: $out"; }
exit $fail
