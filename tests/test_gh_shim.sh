#!/usr/bin/env bash
# Tests #820: tools/gh-shim/gh logs each gh call, then runs the real gh.
# Fake real gh, no network. Usage: bash tests/test_gh_shim.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
SHIM=$ROOT/tools/gh-shim
export GH_LIMIT_DIR=$T/state
unset GH GH_REAL GH_SHIM_SKIP
mkdir -p "$T/real"
cat > "$T/real/gh" <<'STUB'
#!/bin/sh
# echo args; "cat": copy stdin; "fail N": exit N
echo "ARGS:$*"
[ "$1" = cat ] && cat
[ "$1" = fail ] && exit "$2"
exit 0
STUB
chmod +x "$T/real/gh"
P=$SHIM:$T/real:/usr/bin:/bin
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: ${out:-}"; fail=$((fail+1)); fi; }
LOG=$T/state/calls.tsv

out=$(PATH=$P gh issue view 5 -R x); rc=$?
check "S1 args pass through unchanged" '[ "$out" = "ARGS:issue view 5 -R x" ] && [ $rc = 0 ]'
check "S2 one row: epoch, caller, first two args, -, parent (#819 format)" '[ "$(wc -l < $LOG)" = 1 ] && awk -F"\t" "{exit !(\$1~/^[0-9]+\$/ && NF==5 && \$3==\"issue view\" && \$4==\"-\")}" $LOG'

PATH=$P gh fail 7; rc=$?
check "S3 exit code 7 kept" '[ $rc = 7 ]'
PATH=$P gh fail 0 >/dev/null; rc=$?
check "S4 exit code 0 kept" '[ $rc = 0 ]'

out=$(printf 'line1\nline2\n' | PATH=$P gh cat)
check "S5 stdin reaches the real gh" '[ "$out" = "$(printf "ARGS:cat\nline1\nline2")" ]'

# no self-loop: only the shim on PATH (twice, once via a symlink dir)
ln -s "$SHIM" "$T/link"
# PATH has python3 only (CI images have a real gh in /usr/bin)
mkdir "$T/py"; ln -s "$(command -v python3)" "$T/py/python3"
out=$(timeout 10 env "PATH=$SHIM:$T/link:$T/py" "$SHIM/gh" api x 2>&1); rc=$?
check "S6 no real gh: exit 127 at once, no loop" '[ $rc = 127 ] && echo "$out" | grep -q "no real gh"'
out=$(PATH=$T/link:$P timeout 10 gh api y); rc=$?
check "S7 shim reached via symlink dir is skipped too" '[ $rc = 0 ] && [ "$out" = "ARGS:api y" ]'
out=$(timeout 10 env "PATH=$SHIM:$T/py" "GH_REAL=$T/real/gh" gh api z); rc=$?
check "S8 GH_REAL used when PATH has no gh" '[ $rc = 0 ] && [ "$out" = "ARGS:api z" ]'

# callers: three scripts
for n in alpha beta gamma; do printf '#!/bin/bash\ngh pr list\n' > "$T/$n"; done
rm -f "$LOG"
for n in alpha beta gamma; do PATH=$P bash "$T/$n" >/dev/null; done
printf 'import subprocess\nsubprocess.run(["gh","repo","view"])\n' > "$T/delta.py"
PATH=$P python3 "$T/delta.py" >/dev/null
out=$(cut -f2 "$LOG" | sort | tr '\n' ' ')
check "S9 callers named (bash and python scripts)" '[ "$out" = "alpha beta delta.py gamma " ]'

out=$(GH_LIMIT_DIR=$T/state PATH=$P python3 "$ROOT/tools/gh-limit-check" --top)
check "S10 gh-limit-check --top lists them" 'echo "$out" | grep -q alpha && echo "$out" | grep -q delta.py'

# gh_limit.run logs once, not twice (shim told to skip)
rm -f "$LOG"
PATH=$P python3 -I -c "import sys; sys.path.insert(0,'$ROOT/tools'); import gh_limit as g; g.run(['gh','issue','view','1'], caller='viaRun')" 
check "S11 gh_limit.run call is logged once" '[ "$(wc -l < $LOG)" = 1 ] && grep -q viaRun $LOG'

# #819: parent column = the caller's parent, past wrappers (timeout)
printf '#!/bin/bash\ntimeout 10 bash %s\n' "$T/alpha" > "$T/outer-parent"
rm -f "$LOG"; PATH=$P bash "$T/outer-parent" >/dev/null
check "S13 parent column: caller alpha <- outer-parent past timeout" 'awk -F"\t" "NF==5 && \$2==\"alpha\" && \$5==\"outer-parent\"{f=1} END{exit !f}" $LOG'

# #836: GH_CALLER names a caller that runs inline code
rm -f "$LOG"; PATH=$P GH_CALLER=route-prs python3 -I -c 'import subprocess; subprocess.run(["gh","pr","list"])' >/dev/null
check "S14 GH_CALLER names an inline-code caller" 'awk -F"\t" "NF==5 && \$2==\"route-prs\"{f=1} END{exit !f}" $LOG'
rm -f "$LOG"; PATH=$P python3 -I -c 'import subprocess; subprocess.run(["gh","pr","list"])' >/dev/null
check "S15 without GH_CALLER the code text is the name (the bug)" '! awk -F"\t" "\$2==\"route-prs\"{f=1} END{exit !f}" $LOG'

# unwritable log dir must not break the call
out=$(GH_LIMIT_DIR=/proc/nope/x PATH=$P gh issue view 9); rc=$?
check "S12 log failure does not break gh" '[ $rc = 0 ] && [ "$out" = "ARGS:issue view 9" ]'

# #1588: secondary limit seen through the shim -> shared block; next caller waits / fails fast
cat > "$T/real/gh" <<'STUB'
#!/bin/sh
echo x >> "$COUNT"
echo "HTTP 403: You have exceeded a secondary rate limit. retry-after: 30" >&2
exit 1
STUB
export COUNT=$T/count; : > "$COUNT"
rm -f "$T/state/blocked-until"
out=$(PATH=$P gh pr list 2>&1); rc=$?
check "S20 limit answer passes through (rc 1, text kept) and writes the block mark" '[ $rc = 1 ] && echo "$out" | grep -q "secondary rate limit" && [ -s $T/state/blocked-until ] && [ "$(wc -l < $COUNT)" = 1 ]'
out=$(PATH=$P GH_LIMIT_MAX_SLEEP=5 gh pr list 2>&1); rc=$?
check "S21 second caller during the block (longer than cap): rc 75, real gh not called" '[ $rc = 75 ] && [ "$(wc -l < $COUNT)" = 1 ]'
out=$(PATH=$P GH_LIMIT_SLEEP_LOG=$T/sl gh pr list 2>&1); rc=$?
check "S22 second caller within the cap waits (sleep logged) then makes exactly one call" '[ -s $T/sl ] && [ "$(wc -l < $COUNT)" = 2 ]'
rm -f "$T/state/blocked-until"
out=$(PATH=$P GH_SHIM_SKIP=1 gh pr list 2>&1); rc=$?
check "S23 inside gh_limit.run (GH_SHIM_SKIP): shim writes no block" '[ ! -e $T/state/blocked-until ]'
# #1625: the shim forks gh itself (no subprocess import: 25 ms per call on a
# busy host) and still reports a signal death like a shell does (128+N).
cat > "$T/real/gh" <<'STUB'
#!/bin/sh
[ "$1" = die ] && kill -9 $$
echo "E-OUT" >&2
exit 3
STUB
PATH=$P gh die; rc=$?
check "S24 real gh killed by signal 9: exit 137" '[ $rc = 137 ]'
out=$(PATH=$P gh x 2>&1 >/dev/null); rc=$?
check "S25 stderr copied, exit 3 kept" '[ "$out" = E-OUT ] && [ $rc = 3 ]'
out=$(cd "$ROOT/tools" && python3 -X importtime -c "import runpy,sys;sys.argv=[\"gh\"];sys.path.insert(0,\".\");
import gh_limit" 2>&1 | grep -cE "\| +subprocess$")
check "S26 gh_limit import does not load subprocess" '[ "$out" = 0 ]'
# #3560: primary limit seen through the shim: only the spent resource is blocked
cat > "$T/real/gh" <<'STUB'
#!/bin/sh
if [ "$1 $2" = "api rate_limit" ]; then
  r=$(( $(date +%s) + 600 ))
  echo "{\"resources\":{\"core\":{\"remaining\":0,\"reset\":$r},\"graphql\":{\"remaining\":50,\"reset\":$r}}}"; exit 0
fi
echo "$*" >> "$COUNT"
[ "$1" = api ] && { echo "gh: API rate limit exceeded for user ID 1." >&2; exit 1; }
echo ran
STUB
: > "$COUNT"; rm -f "$T/state/blocked-until" "$T/state/blocked-core"
PATH=$P gh api repos/o/r/issues >/dev/null 2>&1
out=$(PATH=$P gh api repos/o/r/pulls 2>&1); rc=$?
check "S30 REST call during the core block: rc 75 names the limit, real gh not called again" '[ $rc = 75 ] && echo "$out" | grep -q "primary rate limit on core" && [ "$(wc -l < $COUNT)" = 1 ] && [ ! -e $T/state/blocked-until ]'
out=$(PATH=$P gh pr list 2>&1); rc=$?
check "S31 pr list (graphql) still runs during the core block" '[ $rc = 0 ] && [ "$out" = ran ]'
c0=$(wc -l < "$COUNT")
out=$(PATH=$P gh run list 2>&1); rc=$?
check "S32 run list (REST, #3609) during the core block: rc 75, real gh not called" '[ $rc = 75 ] && echo "$out" | grep -q "primary rate limit on core" && [ "$(wc -l < $COUNT)" = "$c0" ]'
# #4912: the other way round: graphql spent, core free: REST gh keeps running
cat > "$T/real/gh" <<'STUB'
#!/bin/sh
if [ "$1 $2" = "api rate_limit" ]; then
  r=$(( $(date +%s) + 600 ))
  echo "{\"resources\":{\"core\":{\"remaining\":50,\"reset\":$r},\"graphql\":{\"remaining\":0,\"reset\":$r}}}"; exit 0
fi
echo "$*" >> "$COUNT"
[ "$1 $2" = "pr list" ] && { echo "gh: API rate limit exceeded for user ID 1." >&2; exit 1; }
echo ran
STUB
: > "$COUNT"; rm -f "$T/state/blocked-until" "$T/state/blocked-core" "$T/state/blocked-graphql"
PATH=$P gh pr list >/dev/null 2>&1
c0=$(wc -l < "$COUNT")
out=$(PATH=$P gh issue list 2>&1); rc=$?
check "S33 graphql spent: issue list rc 75 names graphql, real gh not called" '[ $rc = 75 ] && echo "$out" | grep -q "primary rate limit on graphql" && [ "$(wc -l < $COUNT)" = "$c0" ] && [ ! -e $T/state/blocked-core ] && [ ! -e $T/state/blocked-until ]'
out=$(PATH=$P gh api repos/o/r/pulls 2>&1); rc=$?
check "S34 REST api runs during the graphql block" '[ $rc = 0 ] && [ "$out" = ran ]'
out=$(PATH=$P gh run list 2>&1); rc=$?
check "S35 run list (REST) runs during the graphql block" '[ $rc = 0 ] && [ "$out" = ran ]'
echo "passed $pass, failed $fail"
[ $fail = 0 ]
