#!/bin/bash
# Tests for tools/carry-pr-ok (#1317): a manager .ok carries across
# clean main-merges only. Real git: a bare "origin" with main and
# refs/pull/7/head, a clone the tool works in.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { echo "ok   $1"; pass=$((pass+1)); }
no() { echo "FAIL $1"; fail=$((fail+1)); }
C="$D/tools/carry-pr-ok"
export REVIEW_DIR=$T/rv CARRY_GIT_DIR=$T/w
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
# fake gh: `pr view N --json comments` prints the JSON in $T/comments
# (unset: no comments); "unreadable" in it makes gh fail
mkdir -p "$T/bin"
cat >"$T/bin/gh" <<EOF
#!/bin/bash
[ "\$(cat "$T/comments" 2>/dev/null)" = unreadable ] && exit 1
cat "$T/comments" 2>/dev/null || echo '{"comments":[]}'
EOF
chmod +x "$T/bin/gh"; export GH=$T/bin/gh
g() { git -C "$T/w" "$@" >/dev/null 2>&1; }
# fresh repo: main has a.txt and m.txt, branch pr has its own p.txt
setup() {
  rm -rf "$T/o" "$T/w" "$T/rv"; mkdir -p "$T/rv"; chmod 700 "$T/rv"
  git init -q --bare -b main "$T/o"
  git init -q -b main "$T/w"
  printf '1\n2\n3\n' >"$T/w/a.txt"; echo m >"$T/w/m.txt"
  g add -A; g commit -m base
  g remote add origin "$T/o"; g push origin main
  g checkout -b pr; echo p >"$T/w/p.txt"
  printf '1\nPR\n3\n' >"$T/w/a.txt"; g add -A; g commit -m own
  OLD=$(git -C "$T/w" rev-parse HEAD)
  printf 'manager-ok #7 %s\n' "$OLD" >"$T/rv/pr-7-${OLD:0:12}.ok"
  chmod 600 "$T/rv/pr-7-${OLD:0:12}.ok"
}
main_moves() {  # a commit on main ($1 = file to change)
  g checkout main; echo "x$RANDOM" >>"$T/w/$1"; g commit -am mainchange
  g push origin main; g checkout pr
}
publish() { HEAD=$(git -C "$T/w" rev-parse HEAD); g push origin "+pr:refs/pull/7/head"; }
carried() { [ -f "$T/rv/pr-7-${HEAD:0:12}.ok" ]; }

# (a) approve, main merged cleanly -> carried, file passes the gate format
setup; main_moves m.txt; g merge --no-edit main; publish
out=$("$C" 7 "$HEAD"); rc=$?
if [ $rc = 0 ] && carried && [ "$(head -1 "$T/rv/pr-7-${HEAD:0:12}.ok")" = "manager-ok #7 $HEAD" ] \
  && [ "$(stat -c %a "$T/rv/pr-7-${HEAD:0:12}.ok")" = 600 ]; then ok "clean main-merge carries"; else no "clean main-merge carries ($rc $out)"; fi
case "$out" in *"carried from ${OLD:0:12}"*) ok "logs one carry line" ;; *) no "carry line: $out" ;; esac
# two merges in a row, from the carried file -> carries again
main_moves m.txt; g merge --no-edit main; publish
if "$C" 7 "$HEAD" >/dev/null && carried; then ok "second merge carries"; else no "second merge carries"; fi
# --check writes nothing
main_moves m.txt; g merge --no-edit main; publish
if "$C" --check 7 "$HEAD" >/dev/null && ! carried; then ok "--check writes nothing"; else no "--check"; fi

# (b) approve, then a normal commit -> no carry
setup; echo more >>"$T/w/p.txt"; g commit -am more; publish
out=$("$C" 7 "$HEAD"); rc=$?
if [ $rc = 1 ] && ! carried; then ok "own commit: no carry"; else no "own commit: no carry ($rc $out)"; fi
case "$out" in *"not a two-parent merge"*) ok "own commit reason named" ;; *) no "own commit reason: $out" ;; esac
# own commit hidden before a clean merge -> still no carry
setup; echo more >>"$T/w/p.txt"; g commit -am more; main_moves m.txt; g merge --no-edit main; publish
if ! "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "own commit then merge: no carry"; else no "own commit then merge"; fi

# (c) main-merge with a conflict resolved by an edit -> no carry
setup; g checkout main; printf '1\nMAIN\n3\n' >"$T/w/a.txt"; g commit -am conflict
g push origin main; g checkout pr
g merge main 2>/dev/null; printf '1\nPR and MAIN\n3\n' >"$T/w/a.txt"; g add a.txt
g commit --no-edit; publish
out=$("$C" 7 "$HEAD"); rc=$?
if [ $rc = 1 ] && ! carried; then ok "conflict edit: no carry"; else no "conflict edit: no carry ($rc $out)"; fi
case "$out" in *"own change differs"*) ok "conflict reason named" ;; *) no "conflict reason: $out" ;; esac

# merge commit that also re-indents a PR line (whitespace only) -> no carry (#1408)
setup; printf 'if x:\n  y\n' >"$T/w/p.txt"; g commit -qam pyfile
OLD=$(git -C "$T/w" rev-parse HEAD)
printf 'manager-ok #7 %s\n' "$OLD" >"$T/rv/pr-7-${OLD:0:12}.ok"; chmod 600 "$T/rv/pr-7-${OLD:0:12}.ok"
main_moves m.txt; g merge --no-edit --no-commit main
printf 'if x:\n    y\n' >"$T/w/p.txt"; g commit -am "merge main"; publish
out=$("$C" 7 "$HEAD"); rc=$?
if [ $rc = 1 ] && ! carried && [[ $out == *"own change differs"* ]]; then ok "whitespace-only edit: no carry"; else no "whitespace-only edit ($rc $out)"; fi

# merge of a branch that is not main -> no carry
setup; g checkout -b side main; echo s >"$T/w/s.txt"; g add -A; g commit -m side
g checkout pr; g merge --no-edit side; publish
out=$("$C" 7 "$HEAD")
if ! carried && [[ $out == *"is not from main"* ]]; then ok "merge not from main: no carry"; else no "merge not from main: $out"; fi

# forged or loose old file -> no carry
setup; main_moves m.txt; g merge --no-edit main; publish
chmod 666 "$T/rv/pr-7-${OLD:0:12}.ok"
if ! "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "world-writable old file: no carry"; else no "world-writable old file"; fi
chmod 600 "$T/rv/pr-7-${OLD:0:12}.ok"; printf 'manager-ok #8 %s\n' "$OLD" >"$T/rv/pr-7-${OLD:0:12}.ok"
if ! "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "file for another PR: no carry"; else no "file for another PR"; fi
# (d) a send-back newer than the old .ok -> no carry; older one -> carries
setup; main_moves m.txt; g merge --no-edit main; publish
printf '{"comments":[{"body":"x <!-- manager: changes -->","createdAt":"2999-01-01T00:00:00Z"}]}' >"$T/comments"
out=$("$C" 7 "$HEAD"); rc=$?
if [ $rc = 1 ] && ! carried && [[ $out == *"send-back is newer"* ]]; then ok "newer send-back: no carry"; else no "newer send-back ($rc $out)"; fi
printf '{"comments":[{"body":"x <!-- manager: changes -->","createdAt":"2000-01-01T00:00:00Z"}]}' >"$T/comments"
if "$C" 7 "$HEAD" >/dev/null && carried; then ok "older send-back: carries"; else no "older send-back carries"; fi
rm -f "$T/rv/pr-7-${HEAD:0:12}.ok"; echo unreadable >"$T/comments"
if ! "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "comments unreadable: no carry"; else no "comments unreadable"; fi
rm -f "$T/comments"
# no old file at all, and usage
rm -f "$T/rv/"*.ok
if ! "$C" 7 "$HEAD" >/dev/null; then ok "no old file: rc 1"; else no "no old file"; fi
"$C" 7 abc 2>/dev/null; [ $? = 2 ] && ok "usage rc 2" || no "usage rc 2"

# (d) main changes only a CONTEXT line near the PR's hunk -> carries (#1385)
setup; g checkout main; printf '1\n2\n3\n4\n' >"$T/w/a.txt"; g commit -am ctx
g push origin main; g checkout pr; g merge --no-edit main; publish
if "$C" 7 "$HEAD" >/dev/null && carried; then ok "context-only change carries"; else no "context-only change carries"; fi
# (e) an added line edited inside the merge commit -> no carry
setup; g checkout main; printf '1\n2\n3\n4\n' >"$T/w/a.txt"; g commit -am ctx
g push origin main; g checkout pr; g merge --no-edit main
printf '1\nPR2\n3\n4\n' >"$T/w/a.txt"; g commit -qa --amend --no-edit; publish
if ! "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "changed +/- line: no carry"; else no "changed +/- line"; fi
# (g) same added line moved 10 lines down -> no carry
setup; g checkout main; seq 1 20 >"$T/w/b.txt"; g add -A; g commit -m big
g push origin main; g checkout pr; g merge --no-edit main
sed -i '2i PR' "$T/w/b.txt"; g commit -qam ins
OLD=$(git -C "$T/w" rev-parse HEAD)
printf 'manager-ok #7 %s\n' "$OLD" >"$T/rv/pr-7-${OLD:0:12}.ok"
chmod 600 "$T/rv/pr-7-${OLD:0:12}.ok"
main_moves m.txt; g merge --no-edit main
sed -i '/^PR$/d' "$T/w/b.txt"; sed -i '12i PR' "$T/w/b.txt"
g commit -qa --amend --no-edit; publish
if ! "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "moved line: no carry"; else no "moved line"; fi
# (f) git error (unreadable repo) -> no carry
setup; main_moves m.txt; g merge --no-edit main; publish
if ! CARRY_GIT_DIR=$T/nonexistent "$C" 7 "$HEAD" >/dev/null && ! carried; then ok "git error: no carry"; else no "git error"; fi

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
