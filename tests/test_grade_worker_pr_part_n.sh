#!/bin/bash
# shellcheck disable=SC2015,SC1091  # ok() never fails
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4511: grade-worker-pr --preflight refuses a "part N" title or Plan
# without "(part of #N)" or "(PR n of m)", and names both forms.
D=$(cd "$(dirname "$0")/.." && pwd)
G=${1:-$D/tools/grade-worker-pr}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
q() { git -C "$T/r" "$@" >/dev/null 2>&1; }
git init -q -b main "$T/r"
q config user.email t@example.com; q config user.name t
echo a > "$T/r/a"; q add a; q commit -m base
q checkout -b w; echo b > "$T/r/b.md"; q add .; q commit -m w
B="$T/body"
pf() {
  out=$(cd "$T/r" && GRADE_TITLE="$1" "$G" --preflight "$B" main 2>&1)
  rc=$?
}
printf '## Plan\nDo it. See #1.\nLesson: none because test.\n' > "$B"
pf "#9 X part 1"
[ "$rc" = 1 ] && echo "$out" | grep -q "^part: 'part 1'" \
  && ok "title part 1 refused" || no "title ($rc $out)"
echo "$out" | grep -q "(part of #N)' or '(PR n of m)'" \
  && ok "both forms printed" || no "forms ($out)"
pf "#9 X part 1 (part of #8)"
echo "$out" | grep -q "^part:" && no "accepted form refused" \
  || ok "(part of #N) passes the part check"
pf "#9 X (PR 1 of 2) part 1"
echo "$out" | grep -q "^part:" && no "PR n of m refused" \
  || ok "(PR n of m) passes the part check"
printf '## Plan\nBuild part 2 of 3.\n## Other\n' > "$B"
pf "#9 X"
echo "$out" | grep -q "^part: 'part 2 of 3'" \
  && ok "Plan part 2 of 3 refused" || no "plan ($out)"
printf '## Plan\nNo parts.\n## Notes\npart 4\n' > "$B"
pf "#9 X"
echo "$out" | grep -q "^part:" && no "outside Plan refused" \
  || ok "part N outside the Plan is ignored"
exit $fail
