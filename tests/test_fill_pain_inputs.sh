#!/bin/bash
# Tests for tools/fill-pain-inputs (#2295). Fake producers dir only.
# shellcheck disable=SC2016,SC2034,SC2317
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
F=${FILL:-$D/tools/fill-pain-inputs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

P=$T/prod I=$T/in
mkdir -p "$P"
mk() { printf '#!/bin/bash\n%s\n' "$2" >"$P/$1"; chmod +x "$P/$1"; }
run() { "$F" --inputs-dir "$I" --producers-dir "$P" >"$T/out" 2>&1; echo $? >"$T/rc"; }
rc() { [ "$(cat "$T/rc")" = "$1" ]; }

mk ci-failing 'echo run-A'
mk main-red 'echo red-A'
run
t "missing input is filled" '[ "$(cat $I/ci-failing)" = run-A ] && [ "$(cat $I/main-red)" = red-A ]'
t "mode 0644" '[ "$(stat -c %a $I/ci-failing)" = 644 ]'
t "heartbeat written" '[ -f $I/.heartbeat ]'
t "missing producer is skipped, exit 0" 'rc 0 && ! [ -e $I/bad-post ]'
t "no temp files left" '[ -z "$(ls -A $I | grep -v "^ci-failing$\|^main-red$\|^.stamps$\|^.heartbeat$")" ]'

# Fresh input is not refilled.
mk ci-failing 'echo run-B'
run
t "fresh input kept" '[ "$(cat $I/ci-failing)" = run-A ]'

# Stale input is refilled (stamp older than 300 s).
touch -d '2 hours ago' "$I/.stamps/ci-failing"
run
t "stale input refilled" '[ "$(cat $I/ci-failing)" = run-B ]'
t "stamp renewed" '[ "$(( $(date +%s) - $(stat -c %Y $I/.stamps/ci-failing) ))" -lt 100 ]'

# Per-input age: idle-with-work (120 s) stale at 3 min, ci-failing (300 s) not.
mk idle-with-work 'echo idle-1'
run
mk idle-with-work 'echo idle-2'; mk ci-failing 'echo run-C'
touch -d '3 minutes ago' "$I/.stamps/idle-with-work" "$I/.stamps/ci-failing"
run
t "max age is per input" '[ "$(cat $I/idle-with-work)" = idle-2 ] && [ "$(cat $I/ci-failing)" = run-B ]'

# Future stamp counts as stale.
touch -d 'tomorrow' "$I/.stamps/main-red"
mk main-red 'echo red-B'
run
t "future-dated stamp is stale" '[ "$(cat $I/main-red)" = red-B ]'

# Stamp present but output file gone: refilled.
rm "$I/main-red"; mk main-red 'echo red-C'
run
t "stamp without file is refilled" '[ "$(cat $I/main-red)" = red-C ]'

# Output file present but no stamp: refilled.
rm "$I/.stamps/main-red"; mk main-red 'echo red-E'
run
t "file without stamp is refilled" '[ "$(cat $I/main-red)" = red-E ]'

# Failing producer keeps old file and stamp, does not stop the others.
mk ci-failing 'echo half; exit 3'
mk main-red 'echo red-D'
mk bad-post 'echo post-1'
touch -d '2 hours ago' "$I/.stamps/ci-failing" "$I/.stamps/main-red"
before=$(stat -c %Y "$I/.stamps/ci-failing")
run
t "failing producer keeps old file" '[ "$(cat $I/ci-failing)" = run-B ]'
t "failing producer keeps old stamp" '[ "$(stat -c %Y $I/.stamps/ci-failing)" = "$before" ]'
t "later producers still run" '[ "$(cat $I/main-red)" = red-D ] && [ "$(cat $I/bad-post)" = post-1 ]'
t "failure gives exit 1" 'rc 1 && grep -q "FAIL ci-failing" $T/out'
t "heartbeat written after failure" '[ "$(( $(date +%s) - $(stat -c %Y $I/.heartbeat) ))" -lt 100 ]'

# A producer that fails on first run leaves no file.
mk worker-unsaved 'exit 1'
run
t "failed first run makes no file" '! [ -e $I/worker-unsaved ]'

# Usage.
t "no inputs dir is exit 2" '"$F" --producers-dir "$P" >/dev/null 2>&1; [ $? = 2 ]'
t "env inputs dir works" 'PAIN_INPUTS_DIR=$T/in2 PAIN_PRODUCERS_DIR=$P "$F" >/dev/null; [ "$(cat $T/in2/main-red)" = red-D ]'

[ $fail = 0 ] && echo "all ok"
exit $fail
