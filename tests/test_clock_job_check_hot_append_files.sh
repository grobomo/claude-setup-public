#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4128: check-hot-append-files alarms on a file that 8 merged commits
# only appended to, not on a mixed-edit file, and only once.
J="$(cd "$(dirname "$0")/.." && pwd)/modules/clock/user-jobs.d/check-hot-append-files"
[ -n "$JOB" ] && J="$JOB"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
R="$T"/r; mkdir "$R"; cd "$R" || exit 1
git init -q -b main; git config user.email t@t; git config user.name t
seq 1 3 > app.txt; seq 1 9 > mix.txt; echo a > split_was; git add .; git commit -qm base
for i in 1 2 3 4 5 6 7 8; do
  echo "row $i" >> app.txt
  echo "edit $i" >> mix.txt; sed -i '1s/.*/head '$i'/' mix.txt
  git commit -qam "pr $i"
done
cat > "$T"/fake <<'X'
#!/bin/bash
echo "$@" >> "$FAKE_LOG"
X
chmod +x "$T"/fake
run() { REPO="$R" REF=main STATE_DIR="$T"/st PAIN_RAISE=1 PAIN_RAISE_CMD="$T"/fake FAKE_LOG="$T"/log python3 -I "$J"; }
export FAKE_LOG="$T"/log
run || { echo FAIL run1; exit 1; }
[ "$(grep -c . "$T"/log)" = 1 ] || { echo "FAIL want 1 alarm"; cat "$T"/log; exit 1; }
grep -q -- "--subject app.txt" "$T"/log || { echo FAIL wrong file; exit 1; }
grep -q mix.txt "$T"/log && { echo FAIL mix alarmed; exit 1; }
run
[ "$(grep -c . "$T"/log)" = 1 ] || { echo FAIL repeated; exit 1; }
# split into a directory: no alarm
rm -rf "$T"/st "$T"/log; git rm -q app.txt; mkdir app.txt; echo x > app.txt/a; git add .; git commit -qm split
run; [ ! -s "$T"/log ] || { echo FAIL split; exit 1; }
echo PASS
