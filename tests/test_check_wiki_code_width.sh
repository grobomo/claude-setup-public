#!/bin/bash
# #2767: tools/check-wiki-code-width: 39 columns fails, 38 passes,
# allow-list honored, lines outside a code block are ignored, the real wiki is clean.
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
l38=$(printf 'x%.0s' $(seq 38)); l39=${l38}x
mk() { mkdir -p "$T/$1"; printf '# t\n```\n%s\n```\n' "$2" >"$T/$1/p.md"; }
mk a "$l39"; mk b "$l38"
out=$(bash "$D/tools/check-wiki-code-width" "$T/a"); rc=$?
[ $rc = 1 ] && ok "39 cols exits 1" || no "39 cols rc=$rc"
grep -q "p.md:3: 39" <<<"$out" && ok "prints file:line" || no "no file:line: $out"
bash "$D/tools/check-wiki-code-width" "$T/b" >/dev/null && ok "38 cols exits 0" || no "38 cols failed"
mkdir -p "$T/c"; printf '%s\n' "$l39" >"$T/c/p.md"
bash "$D/tools/check-wiki-code-width" "$T/c" >/dev/null && ok "prose ignored" || no "prose flagged"
# #2771: an allow-listed record may exceed the width.
mkdir -p "$T/d/decisions"; mk d "$l39"
mv "$T/d/p.md" "$T/d/decisions/0002-prereqs-script.md"
bash "$D/tools/check-wiki-code-width" "$T/d" >/dev/null && ok "allow-list skipped" || no "allow-list not honored"
bash "$D/tools/check-wiki-code-width" >/dev/null && ok "real wiki clean" || no "real wiki has wide code"
exit $fail
