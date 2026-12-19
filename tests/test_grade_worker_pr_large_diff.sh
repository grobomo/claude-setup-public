#!/bin/sh
# shellcheck disable=SC2015  # ok() never fails
# Tests for tools/grade-worker-pr N on a PR over GitHub's 300-file
# diff cap (#1491): a fake gh answers HTTP 406 for "pr diff", and the
# tool must grade from a local git diff of a throwaway repo instead.
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/tools/grade-worker-pr}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
q() { git -C "$T/up" "$@" >/dev/null 2>&1; }
# Upstream: main with one file, the PR head (refs/pull/7/head) +2.
git init -q -b main "$T/up"
q config user.email t@example.com; q config user.name t
echo a > "$T/up/a"; q add a; q commit -m base
q checkout -b pr; echo b > "$T/up/b"
mkdir "$T/up/tests"; echo t > "$T/up/tests/t.sh"
q add .; q commit -m head
q update-ref refs/pull/7/head pr; q checkout main
git init -q "$T/clone"
mkdir "$T/bin"
cat > "$T/bin/gh" <<'GH'
#!/bin/sh
case "$*" in
  "pr diff"*) [ -n "$GH_OTHER" ] && { echo "HTTP 500: boom" >&2; exit 1; }
    echo "HTTP 406: Sorry, the diff exceeded the maximum number of files (300). (PullRequest.diff too_large)" >&2; exit 1 ;;
  *baseRefName*) echo main ;;
  *body*) echo "Did it. See #1. Lesson: none because test." ;;
esac
GH
chmod +x "$T/bin/gh"
run() {
  out=$(PATH="$T/bin:$PATH" REPO=o/r PR_GIT_URL="$T/up" \
    GIT_DIR="$T/clone/.git" "$G" 7 2>&1); rc=$?
}
run
echo "$out" | grep -q 'used local git diff of PR 7' && ok "406 -> local git diff note" || no "note ($rc $out)"
[ "$rc" = 0 ] || [ "$rc" = 1 ] && ok "406 -> a grade (rc $rc)" || no "rc $rc ($out)"
echo "$out" | grep -q 'tests ok' && ok "files from git: tests/t.sh seen" || no "files ($out)"
git -C "$T/up" status --porcelain | grep -q . && no "upstream tree touched" || ok "no checkout, tree clean"
GH_OTHER=1 run
[ "$rc" = 2 ] && echo "$out" | grep -q 'gh failed: HTTP 500' && ok "other gh error -> rc 2" || no "other ($rc $out)"
exit $fail
