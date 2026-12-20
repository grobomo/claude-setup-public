#!/bin/bash
# #1297: tests for tools/cut-release (phase 1 of #1293)
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
R=$T/r; git init -q -b main "$R"
day() { date -u -d "$1" +%s; }
commit() { # commit DATE SUBJECT [FILE]
  mkdir -p "$R/$(dirname "${3:-f.txt}")"; echo "$2" >> "$R/${3:-f.txt}"
  git -C "$R" add -A; GIT_AUTHOR_DATE=$1 GIT_COMMITTER_DATE=$1 git -C "$R" commit -q -m "$2"
}
cr() { CUT_RELEASE_REPO=$R CUT_RELEASE_NOW=$NOW bash "$D/tools/cut-release" "$@"; }

commit 2026-10-01T10:00:00Z "#1 first"
NOW=$(day 2026-10-02)
# no tags: first major is an rc, final without rc refused
out=$(cr major --rc); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q '^release: v1.0.0-rc1' && echo "$out" | grep -q -- '- #1 first' && ok "first major dry run: v1.0.0-rc1 with notes" || no "first major dry run: $out"
out=$(cr major); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'starts as a release candidate' && ok "major without rc refused" || no "major without rc refused"
out=$(cr minor --rc); [ $? -eq 1 ] && echo "$out" | grep -q 'only for a major' && ok "--rc on minor refused" || no "--rc on minor refused"
out=$(cr minor --hotfix); [ $? -eq 1 ] && echo "$out" | grep -q 'hotfix is a patch' && ok "--hotfix on minor refused" || no "--hotfix on minor refused"
cr major --rc >/dev/null; [ -z "$(git -C "$R" tag)" ] && [ ! -e "$R/VERSION" ] && ok "dry run changes nothing" || no "dry run changes nothing"

# rc flow: rc1, rc2, final = last rc commit
cr major --rc --apply >/dev/null; git -C "$R" rev-parse -q --verify refs/tags/v1.0.0-rc1 >/dev/null && ok "rc1 tagged" || no "rc1 tagged"
[ "$(cat "$R/VERSION")" = 1.0.0-rc1 ] && [ -f "$R/wiki/releases/v1.0.0-rc1.md" ] && grep -q '^rollback: no' "$R/wiki/releases/v1.0.0-rc1.md" && ok "rc1 VERSION, notes, rollback no" || no "rc1 files"
commit 2026-10-03T10:00:00Z "#2 fix after rc1"
out=$(cr major --rc --apply); echo "$out" | grep -q 'tagged v1.0.0-rc2' && ok "rc2 after rc1" || no "rc2 after rc1: $out"
commit 2026-10-04T10:00:00Z "#3 later work not in the release"
rc2=$(git -C "$R" rev-parse 'v1.0.0-rc2^{commit}')
NOW=$(day 2026-10-05)
out=$(cr major --apply --rollback safe); rc=$?
[ $rc -eq 0 ] && [ "$(git -C "$R" cat-file -t v1.0.0)" = tag ] && [ "$(git -C "$R" rev-parse 'v1.0.0^{commit}')" = "$rc2" ] && [ "$(git -C "$R" cat-file -t 'v1.0.0^{}')" = commit ] && ok "final tag = last rc commit" || no "final tag = last rc commit: $out"
echo "$out" | grep -q -- '#3 later' && no "final notes exclude later work" || ok "final notes exclude later work"
# retag the major at a chosen date (the final tag date is what the cap reads)
retag() { GIT_COMMITTER_DATE=$1 git -C "$R" tag -f -a v1.0.0 -m x "$rc2^{commit}" >/dev/null 2>&1; }
# cap: under 28 days across a month border refuses with the day count
retag 2026-10-25T00:00:00Z; commit 2026-11-09T10:00:00Z "#4 more"
NOW=$(day 2026-11-04)
out=$(cr major --rc); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'only 10 days' && ok "major 10 days after a major refused with reason" || no "10 days: $out"
NOW=$(day 2026-11-20)
out=$(cr major --rc); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'only 26 days' && ok "major 26 days after a major refused (next month)" || no "26 days: $out"
NOW=$(day 2026-11-22)
out=$(cr major --rc); [ $? -eq 0 ] && ok "major 28 days after a major allowed" || no "28 days: $out"
# same calendar month refused even when the day count is fine
retag 2026-10-01T00:00:00Z
NOW=$(day 2026-10-31)
out=$(cr major --rc); rc=$?
[ $rc -eq 1 ] && echo "$out" | grep -q 'same calendar month' && ok "same calendar month refused (30 days apart)" || no "same month: $out"
NOW=$(day 2026-11-01)
out=$(cr major --rc); rc=$?
[ $rc -eq 0 ] && echo "$out" | grep -q '^release: v2.0.0-rc1' && ok "major allowed next month, 31 days" || no "next month: $out"
# the cap does not apply to minor and patch
out=$(cr minor); [ $? -eq 0 ] && echo "$out" | grep -q '^release: v1.1.0 ' && ok "minor ignores the cap" || no "minor: $out"
out=$(cr patch --hotfix); [ $? -eq 0 ] && echo "$out" | grep -q 'hotfix' && echo "$out" | grep -q '^release: v1.0.1 ' && ok "patch hotfix" || no "hotfix: $out"
echo "$out" | grep -q '^rollback: safe' && ok "patch rollback safe by default" || no "patch rollback default"
# nothing merged: refuse
out=$(cr minor --apply); [ $? -eq 0 ] && git -C "$R" tag | grep -qx v1.1.0 && ok "minor apply tags" || no "minor apply: $out"
out=$(cr patch); [ $? -eq 1 ] && echo "$out" | grep -q 'nothing merged' && ok "nothing merged refused" || no "nothing merged: $out"

# root-installed file change forces major
commit 2026-11-02T10:00:00Z "#5 touch gsu" modules/claude/gsu-run/x.sh
for k in minor patch; do
  out=$(cr $k); rc=$?
  [ $rc -eq 1 ] && echo "$out" | grep -q 'must be a MAJOR' && echo "$out" | grep -q 'modules/claude/gsu-run/x.sh' && ok "root file forces major ($k refused)" || no "root $k: $out"
done
NOW=$(day 2026-11-03)
out=$(cr major --rc); echo "$out" | grep -q 'modules/claude/gsu-run/x.sh' && echo "$out" | grep -q 'manual upgrade step' && ok "major lists the root files" || no "major lists root files"
# a tests/ or .md change under a root path is not a root file
git -C "$R" reset -q --hard v1.1.0
commit 2026-11-02T10:00:00Z "#6 docs under system" modules/system/README.md
commit 2026-11-02T11:00:00Z "#7 test" modules/system/tests/t.sh
out=$(cr patch); [ $? -eq 0 ] && ok "NOROOT files (.md, tests/) do not force major" || no "noroot: $out"
# --apply refuses off main and with local edits
git -C "$R" checkout -q -b side; out=$(cr patch --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'runs on main' && ok "apply off main refused" || no "apply off main"
git -C "$R" checkout -q main; echo x >> "$R/f.txt"; out=$(cr patch --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'local edits' && ok "apply with local edits refused" || no "apply dirty"
# detached HEAD (#1460): ok only at a fresh origin/main
git clone -q --bare "$R" "$T/o.git"; git -C "$R" remote add origin "$T/o.git"
git -C "$R" checkout -q main; git -C "$R" checkout -q -- f.txt
git -C "$R" checkout -q --detach HEAD~1
out=$(cr patch --apply); [ $? -eq 1 ] && echo "$out" | grep -q 'only at origin/main' && ok "detached elsewhere refused" || no "detached elsewhere: $out"
git -C "$R" checkout -q --detach main
out=$(cr patch --apply); [ $? -eq 0 ] && echo "$out" | grep -q 'git push origin HEAD:main v' && ok "detached at origin/main ok, HEAD:main hint" || no "detached ok: $out"
git -C "$R" checkout -q main; git -C "$R" reset -q --hard origin/main
exit $fail
