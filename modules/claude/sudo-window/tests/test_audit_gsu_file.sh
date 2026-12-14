#!/usr/bin/env bash
# Tests for #279: planned_by_gsu_file and the setuid scan.
# No root needed: the function is cut out of the script.
# shellcheck disable=SC2016,SC2034
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
S=$HERE/claude-sudo-window.sh
sed -n '/^planned_by_gsu_file() {/,/^}/p' "$S" > "$T/f.sh"
# shellcheck disable=SC1091
. "$T/f.sh"
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); fi; }
# window dir: plan, pinned copy, run log; target = installed file
mk() { # NAME CONTENT-IN-PLAN-FILE LOG-LINE
  D=$T/$1; mkdir -p "$D/files"; printf 'Defaults x\n' > "$D/files/s"
  h=$(sha256sum "$D/files/s" | cut -d' ' -f1)
  printf '$ gsu-file s %s /home/u/s\n$ gsu-run install $GSU_FILES/s /etc/sudoers.d/x\n' "$h" > "$D/plan.md"
  printf '%s\n' "$2" > "$D/run.log"
  cp "$D/files/s" "$D/target"; }
ran='== step 2 (gsu-run): install -m 440 $GSU_FILES/s /etc/sudoers.d/x'
mk a "$ran"
check "1 hash in plan + step used it: planned" 'planned_by_gsu_file "$T/a/target" "$T/a"'
echo 'Defaults evil' > "$T/a/target"
check "2 hash mismatch: not planned (alert)" '! planned_by_gsu_file "$T/a/target" "$T/a"'
mk b "$ran"; echo 'tampered' > "$T/b/files/s"
check "3 pinned copy no longer matches: not planned" '! planned_by_gsu_file "$T/b/target" "$T/b"'
mk c '== step 2 skipped (check was fail): install $GSU_FILES/s /etc/sudoers.d/x'
check "4 step skipped: not planned" '! planned_by_gsu_file "$T/c/target" "$T/c"'
mk d '== step 2 (gsu-run): install $GSU_FILES/s2 /etc/sudoers.d/x'
check "5 step used another name (s2): not planned" '! planned_by_gsu_file "$T/d/target" "$T/d"'
mk e "$ran"; rm "$T/e/plan.md"
check "6 no plan: not planned" '! planned_by_gsu_file "$T/e/target" "$T/e"'
mk f "$ran"
check "7 missing target: not planned" '! planned_by_gsu_file "$T/f/nothing" "$T/f"'
# setuid scan: directories must not match
mkdir -p "$T/z/sub" "$T/z/sd"; touch "$T/z/file"; chmod 2755 "$T/z/sd"; chmod 4755 "$T/z/file"
cmd=$(grep -o 'find / -xdev[^|]*' "$S" | grep 4000 | sed "s|find / -xdev|find $T/z|; s| -newer [^ ]*||")
res=$(eval "$cmd")
check "8 setuid scan: file listed, setgid dir not" '[ "$res" = "$T/z/file" ]'
echo "$pass passed, $fail failed"; [ "$fail" -eq 0 ]
