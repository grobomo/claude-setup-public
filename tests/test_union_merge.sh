#!/bin/sh
# Tests for .gitattributes merge=union on append-only files
# (#278). Uses the repo's real .gitattributes in a temp repo,
# so removing a line there makes these checks fail.
# ok/no never fail, so A && ok || no is safe here.
# shellcheck disable=SC2015
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
# Expected list, kept here on purpose: reading it from
# .gitattributes would let a dropped line go unnoticed.
UNION="wiki/lessons.md wiki/worker-notes.md tools/local-tests.conf"
for f in $UNION; do
  [ -f "$D/$f" ] && ok "$f exists" || no "$f missing (renamed?)"
  # A temp repo with the real .gitattributes: $D may be a plain
  # copy (no .git) where check-attr prints nothing.
  [ -d "$T/attr" ] || { git init -q "$T/attr"; cp "$D/.gitattributes" "$T/attr/"; }
  a=$(git -C "$T/attr" check-attr merge -- "$f" | sed 's/.*: //')
  [ "$a" = union ] && ok "$f has merge=union" \
    || no "$f merge attribute is '$a', want union"
done

# New temp repo with base content for FILE; two branches a, b
# each append one entry. Prints nothing; sets up $T/r.
setup() {
  rm -rf "$T/r"
  git init -q -b main "$T/r"
  cd "$T/r" || exit 1
  git config user.email t@x
  git config user.name t
  cp "$D/.gitattributes" .
  mkdir -p "$(dirname "$1")"
  printf '# Title\n\n**Lesson (#1): old.** Text.\n' > "$1"
  git add -A && git commit -qm base
  git checkout -qb a
  printf '\n**Lesson (#2): from a.** A.\n' >> "$1"
  git commit -qam a
  git checkout -q main
  git checkout -qb b
  printf '\n**Lesson (#3): from b.** B.\n' >> "$1"
  git commit -qam b
}
has_both() { grep -q 'from a' "$1" && grep -q 'from b' "$1" \
  && ! grep -q '^<<<<<<<' "$1"; }

for f in $UNION; do
  setup "$f"
  git merge -q a -m m >/dev/null 2>&1 && has_both "$f" \
    && ok "merge keeps both: $f" || no "merge conflict: $f"
  setup "$f"
  git rebase -q a >/dev/null 2>&1 && has_both "$f" \
    && ok "rebase keeps both: $f" || no "rebase conflict: $f"
done

# Control: a file without the attribute must still conflict,
# else the checks above prove nothing.
setup wiki/README.md
git merge -q a -m m >/dev/null 2>&1 \
  && no "control merged; test is blind" \
  || ok "control conflicts without union"

# Known limit: git drops the blank line between the two new
# entries, so two lesson paragraphs get glued into one.
setup wiki/lessons.md
git merge -q a -m m >/dev/null 2>&1
# An entry starts with "**Lesson" or a "## ... Lesson"
# heading (#286: a heading entry hid a glue). A heading's
# next line may be "**Lesson:**" of the same entry.
glue() {
  awk '/^$/ {inp=0; s=0; h=0; next}
    /^#/ {inp=1; s=/Lesson/; h=1; next}
    !inp {inp=1; s=/^\*\*Lesson/; next}
    /^\*\*Lesson/ && s && !h {print FILENAME ":" NR}
    {h=0}' "$1"
}
[ -n "$(glue wiki/lessons.md)" ] \
  && ok "glue check sees a glued union merge" \
  || no "glue check missed the glued merge"

# The real file: no lesson glued into another lesson.
g=$(glue "$D/wiki/lessons.md")
[ -z "$g" ] && ok "lessons.md: no glued lessons" \
  || no "glued lesson, add a blank line before: $g"

exit $fail
