#!/bin/bash
# #674: tests for tools/check-wiki-numbers and tools/next-wiki-number
# (fake gh on PATH, throwaway git repo with an origin).
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }

# --- check-wiki-numbers
mkdir -p "$T/c/wiki/rca" "$T/c/wiki/decisions"
touch "$T/c/wiki/rca/0001-a.md" "$T/c/wiki/rca/0002-b.md" "$T/c/wiki/decisions/0001-x.md" "$T/c/wiki/rca/README.md"
bash "$D/tools/check-wiki-numbers" "$T/c" >/dev/null && ok "no clash passes" || no "no clash passes"
touch "$T/c/wiki/rca/0002-other.md"
out=$(bash "$D/tools/check-wiki-numbers" "$T/c"); rc=$?
[ $rc -ne 0 ] && echo "$out" | grep -q "0002" && ok "rca duplicate fails" || no "rca duplicate fails"
rm "$T/c/wiki/rca/0002-other.md"; touch "$T/c/wiki/decisions/0001-y.md"
bash "$D/tools/check-wiki-numbers" "$T/c" >/dev/null && no "decisions duplicate fails" || ok "decisions duplicate fails"
bash "$D/tools/check-wiki-numbers" "$D" >/dev/null && ok "real tree has no clash" || no "real tree has no clash"

# --- next-wiki-number
git init -q -b main "$T/o"; cd "$T/o" || exit 1
git config user.email t@x; git config user.name t
mkdir -p wiki/rca wiki/decisions; touch wiki/rca/0003-a.md wiki/rca/README.md wiki/decisions/0007-d.md
git add -A; git commit -qm base
git update-ref refs/remotes/origin/main HEAD
mkdir -p "$T/bin"
cat > "$T/bin/gh" <<'G'
#!/bin/bash
[ -n "$FAKE_GH_FAIL" ] && exit 1
printf '%s' "$FAKE_GH_PATHS"
G
chmod +x "$T/bin/gh"
nxt() { PATH="$T/bin:$PATH" bash "$D/tools/next-wiki-number" "$1" 2>/dev/null; }
[ "$(FAKE_GH_PATHS='' nxt wiki/rca)" = 0004 ] && ok "main only: 0004" || no "main only: 0004"
[ "$(FAKE_GH_PATHS='' nxt wiki/decisions)" = 0008 ] && ok "decisions: 0008" || no "decisions: 0008"
p=$'wiki/rca/0005-pr.md\nwiki/rca/0006-pr2.md\nwiki/decisions/0009-q.md\ntools/x\n'
[ "$(FAKE_GH_PATHS=$p nxt wiki/rca)" = 0007 ] && ok "open PR files counted: 0007" || no "open PR files counted: 0007"
[ "$(FAKE_GH_PATHS=$p nxt wiki/decisions)" = 0010 ] && ok "PR decision counted: 0010" || no "PR decision counted: 0010"
[ "$(FAKE_GH_FAIL=1 nxt wiki/rca)" = 0004 ] && ok "gh failure falls back to main" || no "gh failure falls back to main"
w=$(FAKE_GH_FAIL=1 PATH="$T/bin:$PATH" bash "$D/tools/next-wiki-number" wiki/rca 2>&1 >/dev/null)
echo "$w" | grep -q warning && ok "gh failure warns" || no "gh failure warns"
bash "$D/tools/next-wiki-number" wiki/lessons >/dev/null 2>&1 && no "bad dir rejected" || ok "bad dir rejected"

# --- check-wiki-numbers --open-prs (#1531): fake gh with two PR file lists
cat > "$T/bin/gh" <<'G'
#!/bin/bash
echo "$*" >>"${FAKE_GH_LOG:-/dev/null}"
[ -n "$FAKE_GH_FAIL" ] && exit 1
[ "$2" = view ] && { echo "$FAKE_ME"; exit 0; }
printf '%s' "$FAKE_GH_PATHS"
G
export PR_REPO=o/r   # #1790: the repo comes from env, never a git cwd
op() { PATH="$T/bin:$PATH" bash "$D/tools/check-wiki-numbers" --open-prs "$@"; }
export FAKE_GH_PATHS=$'10 wiki/decisions/0127-old.md\n20 wiki/decisions/0127-new.md\n20 tools/x\n30 wiki/rca/0005-z.md\n'
out=$(op 20); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q "older open PR #10" && echo "$out" | grep -q "Next free number: " && ok "newer PR fails, names older + next number" || no "newer PR fails"
op 10 >/dev/null && ok "older PR passes" || no "older PR passes"
op 30 >/dev/null && ok "other number passes" || no "other number passes"
out=$(env -u GITHUB_REF -u PR_NUMBER FAKE_ME=20 bash -c "PATH=\"$T/bin:\$PATH\" bash \"$D/tools/check-wiki-numbers\" --open-prs"); [ $? -eq 1 ] && ok "number from gh pr view" || no "number from gh pr view"
out=$(FAKE_GH_FAIL=1 op 20); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q "^skip" && ok "gh failure skips, exit 0" || no "gh failure skips"
mkdir "$T/nogh"; for c in awk dirname git; do ln -s "$(command -v $c)" "$T/nogh/$c"; done
out=$(PATH="$T/nogh" /bin/bash "$D/tools/check-wiki-numbers" --open-prs 20); [ $? -eq 0 ] && echo "$out" | grep -q "^skip: gh not found" && ok "no gh in PATH exits 0" || no "no gh in PATH"

# #1790: every gh call carries -R REPO; no repo at all skips with exit 0
L=$T/gh.log; : >"$L"
env -u GITHUB_REF -u PR_NUMBER PR_REPO=o/r FAKE_GH_LOG=$L FAKE_ME=20 PATH="$T/bin:$PATH" bash "$D/tools/check-wiki-numbers" --open-prs >/dev/null
[ "$(grep -c -- '-R o/r' "$L")" = 2 ] && ok "both gh calls carry -R" || no "both gh calls carry -R"
out=$(env -u PR_REPO -u PUBLIC_REPO -u GITHUB_REPOSITORY BOARD_CONFIG=/nonexistent PATH="$T/bin:$PATH" bash "$D/tools/check-wiki-numbers" --open-prs); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q "^skip: no repo" && ok "no repo skips, exit 0" || no "no repo skips"
exit $fail
