#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/post-pinned-progress (#4279): with PROGRESS_GH unset the
# default is plain gh on PATH (not a tools/ file), and the merged-PR list
# names the repo with -R. Only gh is a fake, found first on PATH.
D=$(cd "$(dirname "$0")/.." && pwd)
P=${PP:-$D/tools/post-pinned-progress}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir "$T/bin" "$T/st"
cat >"$T/bin/gh" <<'G'
#!/bin/sh
echo "$@" >>"$GH_ARGS"
echo '[{"title":"#10 VPS install a","mergedAt":"2026-12-31T08:00:00Z"}]'
G
cat >"$T/board" <<'B'
#!/bin/sh
echo '[{"number":10,"status":"Done","state":"CLOSED","labels":["assign-of-1199"],"title":"VPS: install a"}]'
B
chmod +x "$T/bin/gh" "$T/board"
unset PROGRESS_GH
export PATH=$T/bin:$PATH GH_ARGS=$T/args STATE_DIR=$T/st REPO=o/b PROGRESS_NOW=1798718400 PROGRESS_BOARD=$T/board
out=$("$P" --dry-run 2>&1); rc=$?
t "dry run with PROGRESS_GH unset exits 0" "[ $rc = 0 ]"
t "dry run prints the post" "echo '$out' | grep -q 'Cards closed: 1, open: 0'"
t "merged PR list ran plain gh with -R o/b" "grep -q 'pr list -R o/b --state merged' $T/args"
exit $fail
