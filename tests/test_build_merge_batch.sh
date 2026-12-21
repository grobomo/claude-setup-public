#!/bin/bash
# Tests for tools/build-merge-batch (#1394): fake gh, temp repo + origin.
# PRs 1,2,3 clean; 4 edits the file PR 1 edits (conflict); 5 no OK;
# 6 CI red. Dry run pushes nothing; --push opens a draft PR.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
G="git -c user.name=t -c user.email=t@x"
git init -q --bare "$T/origin.git"
git clone -q "$T/origin.git" "$T/w" 2>/dev/null
cd "$T/w" || exit 1
git checkout -q -b main
printf 'a\nb\nc\n' >shared; echo x >f0
seq 1 20 >ren
$G add . && $G commit -qm base && git push -q origin main
pr() { # N FILE CONTENT
  git checkout -q -b "p$1" main
  printf '%s\n' "$3" >"$2"; $G add . && $G commit -qm "pr $1"
  git push -q origin "p$1:refs/pull/$1/head"
  git checkout -q main
}
pr 1 shared S1; pr 2 f2 two; pr 3 f3 three; pr 4 shared S4
pr 5 f5 five; pr 6 f6 six
git checkout -q -b p7 main; git mv ren ren2; $G commit -qm "pr 7"
git push -q origin p7:refs/pull/7/head; git checkout -q main
pr 8 ren "$(seq 1 20 | sed 's/^10$/ten/')"
H() { git rev-parse "p$1"; }
mkdir -p "$T/bin" "$T/rev"
for n in 1 2 3 4 6 7 8; do : >"$T/rev/pr-$n-$(H $n | cut -c1-12).ok"; done
cat >"$T/bin/gh" <<GH
#!/bin/bash
echo "\$*" >>"$T/gh.log"
if [ "\$1 \$2" = "pr view" ]; then
  n=\$3
  case \$n in 6) c=FAILURE;; *) c=SUCCESS;; esac
  h=\$(git --git-dir="$T/origin.git" rev-parse refs/pull/\$n/head)
  case \$n in 9) cf=0;; *) cf=1;; esac
  echo "{\"number\":\$n,\"changedFiles\":\$cf,\"title\":\"#\$n title\",\"state\":\"OPEN\",\"isDraft\":false,\"headRefOid\":\"\$h\",\"statusCheckRollup\":[{\"__typename\":\"CheckRun\",\"status\":\"COMPLETED\",\"conclusion\":\"\$c\"}]}"
elif [ "\$1 \$2" = "pr create" ]; then
  echo https://example.test/o/r/pull/99
fi
GH
chmod +x "$T/bin/gh"
export REPO_DIR="$T/w" GH="$T/bin/gh" PR_REPO=o/r STATE_DIR="$T/st" REVIEW_DIR="$T/rev"
B="$D/tools/build-merge-batch"
M=$(git rev-parse origin/main)

out=$("$B" --max 6 1 2 3 4 5 6 2>&1)
# #1837: PR 9 is empty (changedFiles 0): skipped, even with an OK file
git push -q origin p1:refs/pull/9/head; : >"$T/rev/pr-9-$(H 1 | cut -c1-12).ok"
o9=$("$B" 9 2>&1)
echo "$o9" | grep -q "skipped 9: empty diff" && ok empty-skipped || bad empty-skipped
echo "$out" | grep -q "dropped 4: conflict" && ok conflict-dropped || bad conflict-dropped
echo "$out" | grep -q "skipped 5: no manager OK" && ok no-ok-skipped || bad no-ok-skipped
echo "$out" | grep -q "skipped 6: CI not green" && ok red-skipped || bad red-skipped
tok=$T/st/merge-batch/${M:0:12}.json
python3 -I - "$tok" <<'PY' && ok token-3-trees || bad token-3-trees
import json, sys
t = json.load(open(sys.argv[1]))
assert [p["n"] for p in t["prs"]] == [1, 2, 3], t
assert len({p["tree"] for p in t["prs"]}) == 3
assert t["prs"][-1]["tree"] == t["tree"] and t["pr"] is None
PY
git --git-dir="$T/origin.git" rev-parse -q --verify "refs/heads/batch/${M:0:12}" >/dev/null && bad dry-no-push || ok dry-no-push
grep -q "pr create" "$T/gh.log" && bad dry-no-pr || ok dry-no-pr
[ -z "$(git worktree list | grep merge-batch)" ] && ok worktree-removed || bad worktree-removed

"$B" --max 2 1 2 3 >"$T/o2" 2>&1
python3 -I -c "import json,sys;assert len(json.load(open(sys.argv[1]))['prs'])==2" "$tok" && ok max-2 || bad max-2

"$B" --push 2 3 >"$T/o3" 2>&1
grep -q "pr create .*--draft.*--title batch: #2 #3" "$T/gh.log" && ok push-draft || bad push-draft
git --git-dir="$T/origin.git" rev-parse -q --verify "refs/heads/batch/${M:0:12}" >/dev/null && ok pushed-branch || bad pushed-branch
python3 -I -c "import json,sys;assert json.load(open(sys.argv[1]))['pr']==99" "$tok" && ok token-pr || bad token-pr

# #1511: the sweep runs in $HOME; git calls must not use the cwd.
mkdir -p "$T/away"
out=$(cd "$T/away" && "$B" 2 3 2>&1)
echo "$out" | grep -q "batch: #2 #3" && ok builds-outside-repo || bad "builds-outside-repo: $out"

# #1461: PR 7 renames ren, PR 8 edits ren. GitHub's squash does not
# follow renames, so 8 must be dropped (needs -X no-renames).
out=$("$B" --max 2 7 8 2>&1)
echo "$out" | grep -q "dropped 8: conflict" && ok rename-conflict-dropped || bad rename-conflict-dropped
exit $fail
