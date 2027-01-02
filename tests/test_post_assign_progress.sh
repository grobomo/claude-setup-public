#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Test for tools/post-assign-progress (#4270): text, once-a-day marker,
# VPS-only filter, failed post retried. Board, gh, secretary stubbed.
D=$(cd "$(dirname "$0")/.." && pwd)
P=${PP:-$D/tools/post-assign-progress}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
NOW=1798718400  # 2026-12-31 12:00 UTC, fixed
cat >"$T/board" <<'B'
#!/bin/sh
cat <<J
[{"number":10,"status":"Done","state":"CLOSED","labels":["assign-of-1199"],"title":"VPS: install a"},
 {"number":11,"status":"Verify","state":"OPEN","labels":["assign-of-1199"],"title":"VPS: install b"},
 {"number":12,"status":"Pending approval","state":"OPEN","labels":["assign-of-1199"],"title":"VPS: sudo c"},
 {"number":13,"status":"Queued","state":"OPEN","labels":["assign-of-1199"],"title":"VPS: next d"},
 {"number":14,"status":"Done","state":"CLOSED","labels":["assign-of-1199"],"title":"Fix router"},
 {"number":15,"status":"Done","state":"CLOSED","labels":[],"title":"VPS: other"}]
J
B
cat >"$T/gh" <<'G'
#!/bin/sh
cat <<J
[{"title":"#10 VPS install a","mergedAt":"2026-12-31T08:00:00Z"},
 {"title":"#14 router","mergedAt":"2026-12-31T08:00:00Z"},
 {"title":"#11 VPS old","mergedAt":"2026-12-01T08:00:00Z"}]
J
G
cat >"$T/sec" <<'S'
#!/bin/sh
[ -e "$SEC_FAIL" ] && exit 1
echo "$@" >>"$STATE_DIR/posts"
S
chmod +x "$T/board" "$T/gh" "$T/sec"
mkdir "$T/st"
export STATE_DIR=$T/st REPO=o/b PROGRESS_NOW=$NOW PROGRESS_BOARD=$T/board PROGRESS_GH=$T/gh PROGRESS_SECRETARY=$T/sec
export SEC_FAIL=$T/fail
export GH=true CLAIM_GATE_HOOK=$T/no-such-hook  # gate: stub gh, no check-claims
out=$("$P" --dry-run)
t "text counts closed 1 open 3 verify 1" "echo '$out' | grep -q 'Cards closed: 1, open: 3 (Verify 1)'"
t "text counts 1 merged PR (old and non-VPS skipped)" "echo '$out' | grep -q 'merged in the last 24 h: 1\.'"
t "text names next card and approval" "echo '$out' | grep -q 'next: #13' && echo '$out' | grep -q 'approval: 1\. #12'"
t "dry run posts nothing, no marker" "[ ! -e $T/st/posts ] && [ ! -e $T/st/assign-progress.last ]"
t "text lines fit a phone (38)" "! echo '$out' | awk 'length>38' | grep -q ."
touch "$T/fail"; "$P" >/dev/null 2>&1
t "failed post: no marker (retried next call)" "[ ! -e $T/st/assign-progress.last ]"
rm "$T/fail"
"$P" >/dev/null
t "post goes to the assign card" "grep -q 'o/b#1199' $T/st/posts"
t "marker written" "[ -s $T/st/assign-progress.last ]"
"$P" >/dev/null
t "second call same day: still one post" "[ \$(grep -c ^say $T/st/posts) = 1 ]"
"$P" --force >/dev/null
t "--force posts again" "[ \$(grep -c ^say $T/st/posts) = 2 ]"
rm -f "$T/st/assign-progress.last"; echo 2026-12-31 >"$T/st/pinned-progress.last"
"$P" >/dev/null
t "old state file for today: no double post" "[ \$(grep -c ^say $T/st/posts) = 2 ]"
# #4357: the real claim gate and check-claims, a model that says no to
# every call: the count lines are copies of the kept file, so none reaches it.
cat >"$T/fake.py" <<'PY'
import json, re, sys
s = sys.stdin.read()
if "list the factual claims" in s:
    qs = [re.sub(r" \(evidence \d+\)$", "", l) for l in s.splitlines()
          if re.search(r"^(Cards|PRs|next|Steps)", l)]
    print(json.dumps({"claims": [{"claim": q, "quote": q, "evidence": ""} for q in qs]}))
else:
    print(json.dumps({"verdict": "no"}))
PY
rm -f "$T/st/assign-progress.last" "$T/st/pinned-progress.last" "$T/st/posts"
rm -rf "$T/st/kept-output"
(unset CLAIM_GATE_HOOK; export GH=true CHECK_CLAIMS_GH=true CHECK_CLAIMS_STATE=$T/st CHECK_CLAIMS_TIMEOUT=4 \
   PAIN_CMD=true CHECK_CLAIMS_MODEL="python3 -I $T/fake.py"; "$P" >"$T/real.out" 2>&1)
t "real gate, model says no: the post goes out" "grep -q '^say' $T/st/posts"
K=$(ls "$T"/st/kept-output/*post-assign-progress* 2>/dev/null | head -1)
t "post names the kept file first in Evidence" "grep -q \"^Evidence: $K o/b#1199\" $T/st/posts"
t "kept file has card rows, PR rows and a count line" "grep -q 'card #11: state OPEN, status Verify' $K && grep -q 'PR merged: #10 VPS install a' $K && grep -q '^Cards closed: 1, open: 3 (Verify 1)\.' $K"
t "each count line is tagged (evidence 1)" "[ \$(grep -c '(evidence 1)' $T/st/posts) = 4 ]"
"$P" --bogus >/dev/null 2>&1
t "bad arg exits 2" "[ \$? = 2 ]"
# #5007: an open ask on the card: the post repeats its marker as the
# last line, so the ask stays visible; secretary refuses it otherwise.
cat >"$T/sec2" <<'S'
#!/bin/sh
if [ "$1" = open-ask ]; then echo "<!-- ask: ok|problem -->"; exit 0; fi
# like the real secretary: no marker, no post
for a; do last=$a; done
printf '%s' "$last" | tail -n 1 | grep -q '^<!-- ask:' || { echo "refused: would hide the open question" >&2; exit 2; }
printf '%s' "$last" >"$STATE_DIR/ask-post"
S
chmod +x "$T/sec2"; rm -f "$T/st/assign-progress.last"
PROGRESS_SECRETARY=$T/sec2 "$P" >/dev/null 2>&1
t "open ask: daily post goes out" "[ -s $T/st/ask-post ] && [ -s $T/st/assign-progress.last ]"
t "open ask: its marker is the last line" "tail -n 1 $T/st/ask-post | grep -q '^<!-- ask: ok|problem -->'"
exit $fail
