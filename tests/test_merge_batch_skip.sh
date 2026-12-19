#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for #1462: the merge sweep skips PRs named in a live batch
# token (and batch/ branches); stale tokens skip nothing.
# SW=path overrides the sweep (mutation checks).
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
SW=${SW:-$D/tools/route-merge-green-prs}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/rv" "$T/st/merge-batch"
python3 - "$T/list.json" <<'PY'
import json, sys
def pr(n, br):
    return {"number": n, "headRefName": br, "headRefOid": "%040d" % n,
            "isDraft": True}
json.dump([pr(1, "claude2/1-a"), pr(2, "claude2/2-b"),
           pr(3, "batch/abc"), pr(4, "claude2/4-c"),
           pr(5, "claude2/5-d")], open(sys.argv[1], "w"))
PY
cat >"$T/bin/gh" <<G
#!/bin/sh
case "\$1 \$2" in "pr list") cat "$T/list.json" ;; *) echo '[]' ;; esac
G
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH GH=$T/bin/gh BOARD=$T/bin/board
export PR_REPO=o/p REVIEW_DIR=$T/rv STATE_DIR=$T/st XDG_STATE_HOME=$T/x
export SECRETARY=/bin/true BASE_REF=HEAD
MAIN=$(git -C "$D" rev-parse HEAD)
tok() { printf '{"base":"%s","prs":[{"n":%s}]}\n' "$2" "$3" >"$T/st/merge-batch/$1.json"; }
tok M1 "$MAIN" 1          # live: base is main
tok M2 "$(printf '%040d' 0)" 2   # stale: base moved
tok M4 "$MAIN" 4          # live but old
touch -d '3 hours ago' "$T/st/merge-batch/M4.json"
echo '{broken' >"$T/st/merge-batch/M5.json"
"$SW" >"$T/out" 2>&1; rc=$?
t "sweep exits 0" '[ $rc = 0 ]'
t "PR in live token: skipped, logged" 'grep -q "PR 1 in batch M1, skip" "$T/out" && ! grep -q "PR 1 (" "$T/out"'
t "stale token (base moved): not skipped" 'grep -q "PR 2 (.*draft" "$T/out"'
t "token older than 2 h: not skipped" 'grep -q "PR 4 (.*draft" "$T/out"'
t "broken token: ignored" 'grep -q "PR 5 (.*draft" "$T/out"'
t "batch/ branch: ignored" '! grep -q "PR 3" "$T/out"'
t "helper CLI lists live PR" '[ "$(python3 -I "$D/tools/merge_batch_tokens.py" "$MAIN")" = "1 M1" ]'
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
