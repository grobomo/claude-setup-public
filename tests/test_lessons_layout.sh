#!/bin/bash
# Tests for the one-file-per-lesson layout (#318): two
# branches that each add a lesson merge clean, in any
# order, and the generated index lists both.
# shellcheck disable=SC2015
# a git hook (pre-push) exports GIT_DIR; without this unset the repos below
# would be the real one (#1287)
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }

# Repo with the real tools and wiki skeleton; branches a, b
# from the same main each add a lesson file.
setup() {
  rm -rf "$T/r"; git init -q -b main "$T/r"; cd "$T/r" || exit 1
  git config user.email t@x; git config user.name t
  mkdir -p tools wiki/lessons
  cp "$D/tools/list-lessons" tools/
  cp "$D/tools/check-wiki-links.py" tools/
  cp "$D/wiki/lessons/README.md" wiki/lessons/
  printf -- '- [New](lessons/README.md)\n' > wiki/README.md
  echo "# Old" > wiki/lessons.md
  echo "- [Old](lessons.md)" >> wiki/README.md
  git add -A; git commit -qm base
  for x in a b; do
    git checkout -q main; git checkout -qb $x
    printf '# Lesson: from %s (#%s)\n\nText.\n' $x $x \
      > "wiki/lessons/$RANDOM-$x.md"
    git add -A; git commit -qm "$x"
  done
  git checkout -q a
}

setup
git merge -q b -m m >/dev/null 2>&1 \
  && ok "merge a then b: no conflict" || no "conflict a+b"
out=$(sh tools/list-lessons)
echo "$out" | grep -q 'from a' && echo "$out" | grep -q 'from b' \
  && ok "index lists both lessons" || no "index misses one: $out"
python3 -I tools/check-wiki-links.py wiki >"$T/lk" 2>&1 \
  && ok "link check: new files need no index line" \
  || no "link check: $(cat "$T/lk")"
setup; git checkout -q b
git merge -q a -m m >/dev/null 2>&1 \
  && ok "merge b then a: no conflict" || no "conflict b+a"

# Control: the old layout (both append to one file) must
# conflict, else the checks above prove nothing.
rm -rf "$T/c"; git init -q -b main "$T/c"; cd "$T/c" || exit 1
git config user.email t@x; git config user.name t
printf 'x\n' > l.md; git add -A; git commit -qm base
for x in a b; do
  git checkout -q main; git checkout -qb $x
  printf '\nfrom %s\n' $x >> l.md; git commit -qam $x
done
git checkout -q a
git merge -q b -m m >/dev/null 2>&1 \
  && no "control merged; test is blind" || ok "control: one shared file conflicts"

# Repo state: no lesson file without a title line.
for f in "$D"/wiki/lessons/*.md; do
  [ "${f##*/}" = README.md ] && continue
  # bash read, no spawns: head+grep per file cost ~90% of the suite (#2476)
  IFS= read -r first <"$f" || true
  [[ $first == '# Lesson'* ]] \
    || no "$f: first line must be '# Lesson: ...'"
done
# Repo state: lessons.md is frozen at 100 lessons (#318).
# A new lesson there means a worker used the old layout
# (#331: route-start still said so; PRs 51 and 54).
n=$(grep -cE '^\*\*Lesson:|^### Lesson' "$D/wiki/lessons.md")
[ "$n" -le 100 ] && ok "lessons.md frozen ($n lessons)" \
  || no "lessons.md has $n lessons (max 100): new ones go in wiki/lessons/CARD-slug.md"
# The worker brief names the Topics: line rule; without it
# workers' first push was refused (#1364, #1365, #1370).
b=$(grep 'Add a Lesson' "$D/tools/route-start")
echo "$b" | grep -q 'Topics:' && echo "$b" | grep -q 'wiki/topics.map' \
  && ok "brief names Topics: line and topics.map" \
  || no "tools/route-start lesson line lacks Topics:/wiki/topics.map"
exit $fail
