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
exit $fail
