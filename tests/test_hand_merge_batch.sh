#!/bin/bash
# Tests for hand-merge-pr --batch TOKEN (#1463, phase 2b of
# wiki/plans/batch-merge-train.md). Fake gh, board, secretary; the real
# guard is copied into a temp tree (as test_hand_merge_pr.sh). Batch: PRs
# 1 and 2 (head 1111.., both clean), base M=aa.., trees T1=bb.. T2=cc..,
# batch draft PR 99 whose head B=dd.. has tree T2 and green checks.
# State files in $T/st: main (sha tree), btree, brollup, after.N (main
# after merging PR N). One test per refusal, plus the happy path.
# shellcheck disable=SC2016
set -u
export MANAGER_LOGIN=boss  # #1545
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
M=$T/modules/claude/continuous-work
mkdir -p "$M" "$T/tools" "$T/.github" "$T/bin" "$T/st" "$T/reviews"
cp "$D/modules/claude/continuous-work/guard-protected-merge.py" \
   "$D/modules/claude/continuous-work/block-sudo-probes.py" "$M/"
cp "$D/tools/hand-merge-pr" "$D/tools/route-merge-green-prs" \
   "$D/tools/check-protected-paths" "$D/tools/gh_limit.py" \
   "$D/tools/approve-pr" "$D/tools/public_text.py" "$D/tools/claim_gate.py" "$D/tools/steps-to-pending" "$D/tools/duty-ledger" \
   "$D/tools/board_repo.py" "$D/tools/card_blocked.py" "$D/tools/reddit_hold.py" "$D/tools/merge_lock.py" "$D/tools/refresh_slot.py" "$D/tools/ci_state.py" "$D/tools/pin_word.py" "$D/tools/split_followups.py" "$D/tools/atomic_write.py" "$D/tools/merge_batch_tokens.py" "$D/tools/merge_batch_sweep.py" "$D/tools/merge_priority.py" "$D/tools/merge_batch_bisect.py" "$D/tools/atomic_write.py" "$T/tools/"
cp "$D/.github/CODEOWNERS" "$T/.github/"
a=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
b=bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
c=cccccccccccccccccccccccccccccccccccccccc
d=dddddddddddddddddddddddddddddddddddddddd
h=1111111111111111111111111111111111111111
cat >"$T/bin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/gh.log"
case "\$*" in "api repos/"*"/labels?per_page=100") cat "$T/labels.json" 2>/dev/null || echo '[]'; exit 0 ;; esac
S=$T/st
# #1640: like real gh outside a clone: pr commands need -R o/r
case "\$1" in pr) case " \$* " in *" -R o/r "*) ;; *) echo "fatal: not a git repository" >&2; exit 1 ;; esac ;; esac
H=$h
OK="[[{\"commit_id\":\"\$H\",\"body\":\"Manager: OK\",\"submitted_at\":\"2026-12-16T04:10:00Z\"}]]"
if [ "\$1 \$2" = "pr view" ]; then
  n=\$3
  if [ "\$n" = 99 ]; then
    echo "{\"headRefOid\":\"$d\",\"statusCheckRollup\":\$(cat \$S/brollup)}"; exit 0
  fi
  if [ "\$5" = statusCheckRollup ]; then
    echo '{"statusCheckRollup":[{"__typename":"CheckRun","name":"u","status":"COMPLETED","conclusion":"SUCCESS"}]}'; exit 0
  fi
  case "\$*" in
    *title*) echo "{\"title\":\"#10 Do a thing\",\"body\":\"no steps\",\"headRefOid\":\"\$H\",\"state\":\"OPEN\"}" ;;
    *"json files"*) if [ -e \$S/files ]; then cat \$S/files; else echo '{"files":[]}'; fi ;;
    *) echo "{\"number\":\$n,\"headRefOid\":\"\$H\",\"url\":\"https://github.com/o/r/pull/\$n\"}" ;;
  esac
  exit 0
fi
if [ "\$1 \$2" = "pr merge" ]; then
  [ -e "\$S/after.\$3" ] && cp "\$S/after.\$3" "\$S/main"
  exit 0
fi
# #1605: a failed API read, like the rate limit that hid PR 1069's cause
case "\$4" in
  repos/o/r/commits/main) [ -e \$S/fail.main ] && { echo "gh: API rate limit exceeded (HTTP 403)" >&2; exit 1; } ;;
  repos/o/r/commits/$d) [ -e \$S/fail.btree ] && { echo "gh: API rate limit exceeded (HTTP 403)" >&2; exit 1; } ;;
esac
case "\$4" in
  repos/o/r/commits/main) cat \$S/main ;;
  repos/o/r/commits/$d) cat \$S/btree ;;
  *compare*) echo 0 ;;
  */files) echo '[[{"filename":"wiki/x.md"}]]' ;;
  */reviews) echo "\$OK" ;;
  */comments*) echo '[[]]' ;;
  *) exit 1 ;;
esac
GH
printf '#!/bin/sh\necho "$*" >>"%s/board.log"\nexit 0\n' "$T" >"$T/bin/board"
printf '#!/bin/sh\necho "$*" >>"%s/sec.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\nexit 0\n' >"$T/bin/accept"
chmod +x "$T/bin/"*
export MANAGER_DUTIES_LOG=$T/duties.jsonl CLAUDECODE=1 CLAUDE_AGENT=claude
export XDG_STATE_HOME=$T/xdg
STOP=$T/xdg/claude-setup/merge-batch/STOP
fail=0
GREEN='[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"SUCCESS"},{"__typename":"CheckRun","name":"lint","status":"COMPLETED","conclusion":"SKIPPED"}]'
reset() { # fresh state: main at M, B green with tree T2, token ok
  rm -f "$T/st/"* "$T/gh.log" "$T/sec.log" "$STOP"
  echo "$a $a" >"$T/st/main"          # M, tree of M (not checked)
  echo "$c" >"$T/st/btree"
  echo "$GREEN" >"$T/st/brollup"
  echo "$b $b" >"$T/st/after.1"       # after PR 1: tree T1
  echo "$c $c" >"$T/st/after.2"       # after PR 2: tree T2
  python3 -I -c '
import json,sys
a,b,c,h,p=sys.argv[1:]
json.dump({"base":a,"prs":[{"n":1,"head":h,"tree":b},{"n":2,"head":h,"tree":c}],
 "tree":c,"branch":"batch/aaaa","pr":99},open(p,"w"))' "$a" "$b" "$c" "$h" "$T/tok.json"
}
t() { # name, expected rc, PR, [args]
  out=$(cd "$T/st" && REVIEW_DIR="$T/reviews" REPO=o/board PR_REPO=o/r PATH="$T/bin:$PATH" BOARD="$T/bin/board" \
    SECRETARY="$T/bin/secretary" ACCEPT_CMD="$T/bin/accept" STEPS_PENDING_CMD="$T/bin/accept" \
    python3 -I "$T/tools/hand-merge-pr" "${@:3}" 2>&1); rc=$?
  echo "$out" >"$T/out.log"
  if [ "$rc" = "$2" ]; then echo "ok   $1 (rc $rc)"
  else echo "FAIL $1: want rc $2 got $rc :: $out"; fail=1; fi
}
has() { if grep -q -- "$3" "$T/$2" 2>/dev/null; then echo "ok   $1"; else echo "FAIL $1 ($2 lacks $3)"; fail=1; fi; }
lacks() { if grep -q -- "$3" "$T/$2" 2>/dev/null; then echo "FAIL $1"; fail=1; else echo "ok   $1"; fi; }
B="--batch $T/tok.json"

reset
t "happy path: PR 1" 0 1 $B
has "PR 1 merged" gh.log "pr merge 1 --squash"
lacks "no step 1b compare" gh.log "compare"
t "happy path: PR 2 (main is T1)" 0 2 $B
has "PR 2 merged" gh.log "pr merge 2 --squash"
lacks "no stop file after a good batch" sec.log "batch merge stopped"
[ -e "$STOP" ] && { echo "FAIL stop file exists"; fail=1; } || echo "ok   no stop file"

reset; echo "$a $a" >"$T/st/main"
python3 -I -c '
import json,sys
p=sys.argv[1];t=json.load(open(p));t["prs"][0]["head"]="2"*40;json.dump(t,open(p,"w"))' "$T/tok.json"
t "head moved since the token" 1 1 $B
has "head: says so" out.log "head moved"
lacks "head: no merge" gh.log "pr merge"

reset; echo "$d $a" >"$T/st/main"
t "main moved before PR 1" 1 1 $B
has "main moved: says so" out.log "main moved outside the batch"
lacks "main moved: no merge" gh.log "pr merge"

# #1605: a move that touches the SAME file as the batch PR still refuses
# (the check is on main's sha/tree, never on files; the fake PR 1 lists
# wiki/x.md and the fake main commit is the one that moved).
reset; echo "$d $a" >"$T/st/main"
echo '{"files":[{"path":"wiki/x.md"}]}' >"$T/st/files"
t "same-file move of main before PR 1" 1 1 $B
has "same-file: says so" out.log "main moved outside the batch"
has "same-file: names main and base" out.log "base aaaaaaaaaaaa"
lacks "same-file: no merge" gh.log "pr merge"

# #1605: PR 1 skipped (closed meanwhile): main == base, PR 2 refuses
# with main's sha and tree in the text, so the log names the cause.
reset
t "PR 1 skipped, main == base, PR 2" 1 2 $B
has "skip: names the tree" out.log "tree differs after PR 1: main aaaaaaaaaaaa"
has "skip: names the skipped-PR cause" out.log "skipped earlier PR"
lacks "skip: no merge" gh.log "pr merge"

# #1605: a failed read names gh's error, not a bare "cannot read main"
reset; : >"$T/st/fail.main"
t "gh api fails for main" 1 1 $B
has "read main: names the gh error" out.log "cannot read main: gh: API rate limit exceeded"
lacks "read main: no merge" gh.log "pr merge"
reset; : >"$T/st/fail.btree"
t "gh api fails for the batch commit" 1 1 $B
has "read B: names the gh error" out.log "cannot read batch commit: gh: API rate limit exceeded"
lacks "read B: no merge" gh.log "pr merge"

reset; echo "$d $d" >"$T/st/main"
t "main moved between PR 1 and 2" 1 2 $B
has "main tree: says so" out.log "main moved outside the batch"
lacks "main tree: no merge" gh.log "pr merge"

reset; echo '[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"FAILURE"}]' >"$T/st/brollup"
t "batch CI red" 1 1 $B
has "red: says so" out.log "batch CI failed (unit)"
lacks "red: no merge" gh.log "pr merge"
reset; echo '[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"FAILURE","startedAt":"2026-12-22T08:43:00Z"},{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"SUCCESS","startedAt":"2026-12-22T09:15:00Z"}]' >"$T/st/brollup"
t "batch CI: old FAILURE, newer SUCCESS of one name" 0 1 $B
has "newest run: merges" gh.log "pr merge"
reset; echo '[{"__typename":"CheckRun","name":"unit","status":"IN_PROGRESS","conclusion":""}]' >"$T/st/brollup"
t "batch CI running" 1 1 $B
has "running: says so" out.log "batch CI still running"
echo '[]' >"$T/st/brollup"
t "batch CI has no checks" 1 1 $B
has "no checks: says so" out.log "no CI checks"
reset; echo "$d" >"$T/st/btree"
t "batch commit has another tree" 1 1 $B
has "B tree: says so" out.log "not the token's tree"
has "B tree: names got and want" out.log "got dddddddddddd, want cccccccccccc"
lacks "B tree: no merge" gh.log "pr merge"

reset; echo "$d $d" >"$T/st/after.1"
t "tree mismatch after merge 1" 2 1 $B
has "mismatch: alarm line" out.log "ALARM batch merge PR 1"
has "mismatch: secretary alert" sec.log "batch merge stopped at PR 1"
[ -e "$STOP" ] && { echo "FAIL mismatch: stop file written (0136)"; fail=1; } || echo "ok   mismatch: no stop file"
# STOP is for people only: one made by hand still refuses.
mkdir -p "${STOP%/*}"; echo held >"$STOP"
echo "$b $b" >"$T/st/main"; rm -f "$T/gh.log"
t "stopped: PR 2 refused" 1 2 $B
has "stopped: says so" out.log "batch merges stopped"
lacks "stopped: no merge" gh.log "pr merge"
rm -f "$STOP"
t "stop file removed: PR 2 merges" 0 2 $B

reset; ln -s "$T/tok.json" "$T/link.json"
t "symlinked token" 1 1 --batch "$T/link.json"
has "symlink: says so" out.log "symlink"
lacks "symlink: no merge" gh.log "pr merge"
t "missing token" 1 1 --batch "$T/none.json"
echo '{"base":' >"$T/bad.json"
t "malformed token" 1 1 --batch "$T/bad.json"
for k in 'del t["tree"]' 't["tree"]="x"' 't["tree"]=t["prs"][0]["tree"]' 't=[1]' 't["prs"]="ab"'; do
  reset; python3 -I -c '
import json,sys
p=sys.argv[1];t=json.load(open(p));exec(sys.argv[2]);json.dump(t,open(p,"w"))' "$T/tok.json" "$k"
  t "token refused: $k" 1 1 $B
  has "says malformed: $k" out.log "token.*malformed"
  lacks "no traceback: $k" out.log "Traceback"
  lacks "no merge: $k" gh.log "pr merge"
done
reset
t "PR not in token" 1 3 $B
has "not in token: says so" out.log "not in the batch token"
t "--batch without a path" 4 1 --batch
reset
t "no --batch: step 1b as before" 0 1
has "1b ran" gh.log "compare"
# #1549: the priority hold (tools/merge_priority.py), not for --batch merges.
PRI=$T/xdg/claude-setup/merge-batch/PRIORITY
pri() { # age in seconds
  mkdir -p "$(dirname "$PRI")"
  printf '{"prs":[7,8],"files":["tools/hot"],"since":%s}' "$(( $(date +%s) - $1 ))" >"$PRI"
}
reset; pri 60; echo '{"files":[{"path":"tools/hot"}]}' >"$T/st/files"
t "priority: overlapping PR waits (rc 3)" 3 1
has "priority: says waits for batch" out.log "waits for batch \[7, 8\]"
lacks "priority: no merge" gh.log "pr merge"
echo '{"files":[{"path":"wiki/y.md"}]}' >"$T/st/files"
t "priority: disjoint PR merges" 0 1
has "priority disjoint: merged" gh.log "pr merge 1 --squash"
reset; pri 60; echo '{"files":[{"path":"tools/hot"}]}' >"$T/st/files"
t "priority: --batch merge is never held" 0 1 $B
reset; pri 2760; echo '{"files":[{"path":"tools/hot"}]}' >"$T/st/files"
t "priority 46 min old: ignored, merges" 0 1
[ -e "$PRI" ] && { echo "FAIL old PRIORITY not removed"; fail=1; } || echo "ok   old PRIORITY removed"
# #1590: single merger: a hold-all PRIORITY holds any serial PR, any files
holdall() { mkdir -p "$(dirname "$PRI")"
  printf '{"prs":[7,8],"files":["*"],"since":%s}' "$(( $(date +%s) - 60 ))" >"$PRI"; }
reset; holdall; echo '{"files":[{"path":"wiki/y.md"}]}' >"$T/st/files"
t "hold-all: serial PR with other files waits (rc 3)" 3 1
has "hold-all: says in flight" out.log "in flight"
lacks "hold-all: no merge" gh.log "pr merge"
reset; holdall
t "hold-all: --batch merge is never held" 0 1 $B
rm -f "$PRI"
# #1640: no repo known: refuse, never fall back to the cwd
reset
out=$(cd "$T/st" && env -u PR_REPO -u PUBLIC_REPO BOARD_CONFIG=/nonexistent PATH="$T/bin:$PATH" python3 -I "$T/tools/hand-merge-pr" 1 2>&1); rc=$?
if [ "$rc" = 1 ] && echo "$out" | grep -q "no repo"; then echo "ok   no repo: refused"; else echo "FAIL no repo: rc $rc $out"; fail=1; fi
# #1599: the sweep's _merge_group drives the REAL hand-merge-pr
cat >"$T/drive.py" <<'PY'
import subprocess, sys
sys.path.insert(0, sys.argv[1] + "/tools")
import merge_batch_sweep as m
class C:
    def __init__(self):
        self.open_prs, self.logs, self.done = {"1", "2"}, [], []
        self.last_err = "STALE"; self.hand_cmd = sys.argv[2]
    def log(self, x): self.logs.append(x)
    def merged(self, n): self.done.append(n)
    def call(self, cmd, *a):
        r = subprocess.run(["python3", "-I", cmd] + [str(x) for x in a],
                           capture_output=True, text=True)
        e = [x for x in r.stderr.splitlines() if x.strip()]
        self.last_err = e[-1] if e else ""
        return r.returncode, r.stdout
c = C()
ok = m._merge_group(c, {"token": sys.argv[3]}, [1, 2])
print("RESULT", "ok" if ok else "refused", c.done)
print("\n".join(c.logs))
PY
sweep() { rm -f "$T/drive.out"; (cd "$T/st" && REVIEW_DIR="$T/reviews" REPO=o/board PR_REPO=o/r PATH="$T/bin:$PATH" BOARD="$T/bin/board" \
  SECRETARY="$T/bin/secretary" ACCEPT_CMD="$T/bin/accept" STEPS_PENDING_CMD="$T/bin/accept" \
  python3 -I "$T/drive.py" "$T" "$T/tools/hand-merge-pr" "$T/tok.json" >"$T/drive.out" 2>&1) || cat "$T/drive.out"; }
reset; sweep
has "sweep: green batch of 2 merged" drive.out "RESULT ok \[1, 2\]"
has "sweep: PR 1 logged in train order" drive.out "PR 1 merged in train order"
has "sweep: PR 2 logged in train order" drive.out "PR 2 merged in train order"
o1=$(grep -n "pr merge 1 " "$T/gh.log" | head -1 | cut -d: -f1)
o2=$(grep -n "pr merge 2 " "$T/gh.log" | head -1 | cut -d: -f1)
if [ -n "$o1" ] && [ -n "$o2" ] && [ "$o1" -lt "$o2" ]; then echo "ok   sweep: gh merged 1 before 2"; else echo "FAIL sweep: merge order"; fail=1; fi
reset; echo '[{"__typename":"CheckRun","name":"unit","status":"COMPLETED","conclusion":"FAILURE"}]' >"$T/st/brollup"
sweep
has "sweep: refused batch -> serial" drive.out "RESULT refused \[\]"
has "sweep: refusal reason logged" drive.out "refused (rc 1); serial path: not merged: batch CI failed (unit)"
lacks "sweep: stale last_err not logged" drive.out "STALE"
lacks "sweep: refused, no merge" gh.log "pr merge"
echo "fail=$fail"
[ "$fail" = 0 ]
