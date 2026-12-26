#!/bin/bash
# Tests for tools/run-mutation (#519). Uses a throwaway git repo.
# Env: RM=path of the tool (default: this repo's), for mutants.
D=$(cd "$(dirname "$0")/.." && pwd)
RM=${RM:-$D/tools/run-mutation}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export TMPDIR="$T/tmp"; mkdir -p "$TMPDIR"
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
R=$T/repo; mkdir -p "$R"; cd "$R" || exit 2
git init -q
printf 'a=1\nb=2\nb=2\n' > f.txt
printf 'u=1\n' > g.txt
git add . && git -c user.name=t -c user.email=t@t commit -qm i
# uncommitted: modified tracked, untracked, deleted
echo 'e=5' >> f.txt
echo new > untracked.txt
git rm -q --cached g.txt; rm g.txt
sum() { find . -path ./.git -prune -o -type f -print0 \
  | sort -z | xargs -0 sha256sum | sha256sum; }
left() { find "$TMPDIR" -mindepth 1 | wc -l; }
chk='grep -q "^a=1$" f.txt'
before=$(sum)

out=$("$RM" f.txt 'a=1' 'a=9' -- sh -c "$chk"); rc=$?
[ $rc = 0 ] && [ "$(echo "$out" | head -1)" = CAUGHT ] \
  && ok "caught -> rc 0" || no "caught ($rc: $out)"
out=$("$RM" f.txt 'e=5' 'e=6' -- sh -c "$chk"); rc=$?
[ $rc = 1 ] && [ "$(echo "$out" | head -1)" = "NOT CAUGHT" ] \
  && ok "not caught -> rc 1" || no "not caught ($rc: $out)"
# copy holds uncommitted state: untracked file visible, deleted gone
out=$("$RM" f.txt 'e=5' 'x' -- sh -c \
  'test -f untracked.txt && ! test -e g.txt'); rc=$?
[ $rc = 1 ] && ok "copy has uncommitted state" \
  || no "copy state ($rc: $out)"
out=$("$RM" f.txt 'zzz' 'y' -- echo ran); rc=$?
[ $rc = 2 ] && ! echo "$out" | grep -q ran \
  && ok "OLD 0 times -> rc 2, nothing run" || no "old 0 ($rc)"
out=$("$RM" f.txt 'b=2' 'y' -- echo ran 2>&1); rc=$?
[ $rc = 2 ] && ! echo "$out" | grep -q '^ran' \
  && ok "OLD 2 times -> rc 2, nothing run" || no "old 2 ($rc)"
[ "$(sum)" = "$before" ] && ok "real tree unchanged" \
  || no "real tree CHANGED"
[ "$(left)" = 0 ] && ok "temp removed (all above)" \
  || no "temp left: $(ls "$TMPDIR")"

# temp removed when test command fails or is killed
"$RM" f.txt 'e=5' 'x' -- false >/dev/null
[ "$(left)" = 0 ] && ok "temp removed: test fails" || no "left after fail"
"$RM" f.txt 'e=5' 'x' -- sleep "3$$" >/dev/null 2>&1 &
p=$!; sleep 1
[ "$(left)" -gt 0 ] && ok "temp exists while running" || no "no temp"
kill -TERM $p; wait $p 2>/dev/null; sleep 0.5
[ "$(left)" = 0 ] && ok "temp removed: tool killed" || no "left after kill"
{ sleep 0.5; pgrep -fx "sleep 3$$"; } >/dev/null && no "sleep survived" \
  || ok "test cmd killed too"

# --file: several mutants, fresh copy each, summary
printf 'f.txt\ta=1\ta=9\nf.txt\te=5\te=6\n' > "$T/m.txt"
out=$("$RM" --file "$T/m.txt" -- sh -c "$chk"); rc=$?
echo "$out" | grep -q '^CAUGHT' && echo "$out" | grep -q '^NOT CAUGHT' \
  && echo "$out" | grep -q 'caught 1, missed 1, error 0' && [ $rc = 1 ] \
  && ok "--file summary" || no "--file ($rc: $out)"
echo "$out" | awk 'length>38{b=1} END{exit b}' \
  && ok "summary fits 38 cols" || no "summary too wide"
printf 'f.txt\tzzz\ty\n' > "$T/m2.txt"
"$RM" --file "$T/m2.txt" -- true >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "--file bad mutant -> rc 2" || no "--file bad ($rc)"
[ "$(sum)" = "$before" ] && ok "real tree unchanged (end)" \
  || no "real tree CHANGED (end)"
# deleted tracked file listed LAST: must be skipped (pipefail)
R2=$T/repo2; mkdir -p "$R2"
( cd "$R2" && git init -q && echo 'a=1' > a.txt && echo z > zz.txt \
  && git add . && git -c user.name=t -c user.email=t@t commit -qm i \
  && rm zz.txt ) >/dev/null
out=$(cd "$R2" && git ls-files -z | tr '\0' '\n' | tail -1)
[ "$out" = zz.txt ] || no "setup: zz.txt not last ($out)"
out=$(cd "$R2" && "$RM" a.txt 'a=1' 'a=9' -- grep -q a=1 a.txt 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -q '^CAUGHT' \
  && ok "deleted last file skipped" || no "deleted last ($rc: $out)"
# #640: copy errors name the real cause (stderr not hidden)
B=$T/bin; mkdir -p "$B"
for c in git python3 bash sh cat tr head cut mktemp rm kill cp xargs readlink tail sed grep timeout; do
  ln -s "$(command -v $c)" "$B/$c"; done
# #659: no tar on the host must still work
out=$(PATH=$B "$RM" f.txt 'e=5' 'x' -- sh -c 'grep -q e=5 f.txt' 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -q '^CAUGHT' \
  && ok "no tar -> still works" || no "no tar ($rc: $out)"
rm -f "$B/xargs"
out=$(PATH=$B "$RM" f.txt 'e=5' 'x' -- true 2>&1); rc=$?
[ $rc = 2 ] && echo "$out" | grep -q 'needs xargs' \
  && echo "$out" | grep -q "PATH=$B" \
  && ok "missing tool -> names it and PATH" || no "no xargs ($rc: $out)"
# copy error shown (cp stub fails)
rm -f "$B/cp"
printf '#!/bin/sh\necho "cp: stub boom" >&2\nexit 2\n' > "$B/cp"
chmod +x "$B/cp"
ln -s "$(command -v xargs)" "$B/xargs"
out=$(PATH=$B "$RM" f.txt 'e=5' 'x' -- true 2>&1); rc=$?
[ $rc = 2 ] && echo "$out" | grep -q 'stub boom' \
  && echo "$out" | grep -q 'copy failed' \
  && ok "cp error shown" || no "cp err ($rc: $out)"
[ "$(left)" = 0 ] && ok "temp removed after copy fail" \
  || no "temp left after copy fail"
# #2144: hard time limit
out=$(RUN_MUTATION_TIMEOUT=2 "$RM" f.txt 'e=5' 'x' -- sleep 30 2>&1); rc=$?
[ $rc = 3 ] && echo "$out" | grep -q 'timed out after 2 s: run one test file' \
  && ok "slow test ends at limit, rc 3" || no "timeout ($rc: $out)"
SECONDS=0
out=$(RUN_MUTATION_TIMEOUT=4 "$RM" f.txt 'e=5' 'x' -- sh -c 'sleep 2; grep -q e=5 f.txt' 2>&1); rc=$?
[ $rc = 0 ] && echo "$out" | grep -q '^CAUGHT' && [ $SECONDS -lt 20 ] \
  && ok "env override raises limit" || no "override ($rc: $out)"
out=$(RUN_MUTATION_TIMEOUT=abc "$RM" f.txt 'e=5' 'x' -- true 2>&1); rc=$?
[ $rc = 2 ] && ok "bad limit -> rc 2" || no "bad limit ($rc)"
[ "$(left)" = 0 ] && ok "temp removed after timeout" || no "temp left"
# #2328: untracked nested repo skipped, tracked files kept
R3=$T/repo3; mkdir -p "$R3/inner"
( cd "$R3/inner" && git init -q && echo x > in.txt \
  && git add . && git -c user.name=t -c user.email=t@t commit -qm i
  cd "$R3" && git init -q && echo 'a=1' > a.txt && echo k > k.txt ) >/dev/null
out=$(cd "$R3" && "$RM" a.txt 'a=1' 'a=9' -- sh -c \
  'test -f k.txt && test -f a.txt && ! test -e inner' 2>&1); rc=$?
[ $rc = 1 ] && echo "$out" | grep -q '^NOT CAUGHT' \
  && ok "nested repo not copied, files kept" || no "nested ($rc: $out)"
# #2328: unsafe user-bus line -> refuse before the mutant runs
a=analyze; R4=$T/repo4; mkdir -p "$R4/tests"
cp "$D/tests/test_no_unsafe_user_verify.sh" "$R4/tests/"
( cd "$R4" && git init -q && echo 'a=1' > a.txt \
  && echo "systemd-$a --user verify x.service" > bad.sh ) >/dev/null
out=$(cd "$R4" && "$RM" a.txt 'a=1' 'a=9' -- sh -c 'echo ran' 2>&1); rc=$?
[ $rc = 2 ] && echo "$out" | grep -q 'bad.sh' \
  && ! echo "$out" | grep -q '^ran' \
  && ok "unsafe line -> rc 2, mutant not run" || no "unsafe ($rc: $out)"
rm -f "$R4/bad.sh"
out=$(cd "$R4" && "$RM" a.txt 'a=1' 'a=9' -- true 2>&1); rc=$?
[ $rc = 1 ] && ok "clean tree with check runs" || no "clean ($rc: $out)"
# #2480: the copy's git index lists untracked files (tests call
# git ls-files), and a call stays cheap: user+sys CPU under 3 s on
# this tree (was about 6.8 s with the bash read loop and git add).
out=$(cd "$R3" && "$RM" a.txt 'a=1' 'a=9' -- sh -c \
  'git ls-files | grep -qx k.txt && git ls-files | grep -qx a.txt' 2>&1); rc=$?
[ $rc = 1 ] && ok "copy index lists untracked files" \
  || no "copy index ($rc: $out)"
cpu=$( cd "$D" && { TIMEFORMAT="%U %S"; time "$RM" tools/run-mutation 'set -u' 'set -u' -- true >/dev/null 2>&1; } 2>&1 \
  | awk '{printf "%d", ($1+$2)*1000}')
[ "${cpu:-99999}" -lt 3000 ] && ok "CPU per call ${cpu} ms < 3000" \
  || no "CPU per call ${cpu} ms (limit 3000)"
# #3167: a failing unmutated baseline is an ERROR, not CAUGHT
out=$("$RM" f.txt 'a=1' 'a=1' -- sh -c 'exit 1' 2>&1); rc=$?
[ $rc = 2 ] && echo "$out" | grep -q '^ERROR: tests fail without the mutation (rc 1)' \
  && ! echo "$out" | grep -q CAUGHT \
  && ok "baseline fails -> rc 2, ERROR" || no "baseline ($rc: $out)"
out=$(RUN_MUTATION_TIMEOUT=2 "$RM" f.txt 'a=1' 'a=1' -- sleep 30 2>&1); rc=$?
[ $rc = 3 ] && ok "baseline timeout -> rc 3" || no "base timeout ($rc)"
# --file: the baseline runs once, not once per mutant
printf 'f.txt\ta=1\ta=9\nf.txt\te=5\te=6\n' > "$T/m3.txt"
: > "$T/count"
out=$("$RM" --file "$T/m3.txt" -- sh -c "echo x >> $T/count; $chk"); rc=$?
[ "$(wc -l < "$T/count")" = 3 ] && [ $rc = 1 ] \
  && ok "--file: 1 baseline + 2 mutants = 3 runs" \
  || no "--file runs $(wc -l < "$T/count") ($rc: $out)"
out=$("$RM" --file "$T/m3.txt" -- false 2>&1); rc=$?
[ $rc = 2 ] && echo "$out" | grep -q '^ERROR: tests fail' \
  && ok "--file failing baseline -> rc 2" || no "--file base ($rc: $out)"
# #3173: a bad first row is one ERROR row; the run goes on
for bad in 'f.txt\tzzz\ty' 'nofile.txt\ta=1\ta=9'; do
  printf '%b\nf.txt\ta=1\ta=9\n' "$bad" > "$T/m4.txt"
  : > "$T/count"
  out=$("$RM" --file "$T/m4.txt" -- sh -c "echo x >> $T/count; $chk" 2>&1); rc=$?
  [ $rc = 2 ] && echo "$out" | grep -q '^ERROR ' \
    && echo "$out" | grep -q '^CAUGHT ' \
    && echo "$out" | grep -qx 'caught 1, missed 0, error 1' \
    && [ "$(wc -l < "$T/count")" = 2 ] \
    && ok "--file bad row 1 ($bad) -> ERROR, run goes on" \
    || no "--file bad row 1 ($bad: $rc, $(wc -l < "$T/count") runs: $out)"
done
: > "$T/count"
out=$("$RM" f.txt 'zzz' 'y' -- sh -c "echo x >> $T/count" 2>&1); rc=$?
[ $rc = 2 ] && [ ! -s "$T/count" ] \
  && ok "single bad OLD -> rc 2, no baseline" || no "single bad OLD ($rc: $out)"
# FAIL lines first on CAUGHT and failing baseline (#3237)
oks='for i in 1 2 3 4 5 6; do echo ok $i; done'
mk() { # $1 = FAIL lines; exit 1 only when mutated
  echo "grep -q '^a=1' f.txt && exit 0; printf '$1'; $oks; exit 1"; }
out=$("$RM" f.txt a=1 a=9 -- sh -c "$(mk 'FAIL first check\n')"); rc=$?
echo "$out" | grep -q 'FAIL first check' && [ $rc = 0 ] \
  && ok "CAUGHT shows FAIL first check" || no "fail first ($rc: $out)"
out=$("$RM" f.txt a=1 a=9 -- sh -c \
  "$(mk 'FAIL a\nFAIL b\nFAIL c\nFAIL d\nFAIL e\n')")
echo "$out" | grep -q 'FAIL a' && echo "$out" | grep -q 'FAIL b' \
  && echo "$out" | grep -q 'FAIL c' \
  && ! echo "$out" | grep -q 'FAIL [de]' \
  && ok "only first 3 FAIL lines" || no "3 fail lines: $out"
out=$("$RM" f.txt a=1 a=9 -- sh -c "$(mk 'FAIL: test_x\n')")
echo "$out" | grep -q 'FAIL: test_x' \
  && ok "FAIL: test_x counts" || no "FAIL: colon: $out"
out=$("$RM" f.txt a=1 a=9 -- sh -c \
  "echo 'FAIL base'; $oks; exit 1"); rc=$?
echo "$out" | grep -q '^ERROR' && echo "$out" | grep -q 'FAIL base' \
  && [ $rc = 2 ] && ok "baseline ERROR shows FAIL" \
  || no "baseline fail ($rc: $out)"
out=$("$RM" f.txt a=1 a=9 -- sh -c \
  "$(mk 'FAIL aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n')")
echo "$out" | awk 'length>38{b=1} END{exit b}' \
  && ok "FAIL output fits 38 cols" || no "wide: $out"
exit $fail
