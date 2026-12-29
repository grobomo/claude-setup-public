#!/bin/bash
# Every context: fork skill under modules/ must limit its tools
# (#4093). Docs: code.claude.com/docs/en/skills, field
# disallowed-tools: "With context: fork, it applies to the
# forked subagent's calls."
# Usage: test_skill_fork_tool_limits.sh [ROOT] (ROOT is dropped by the hermetic header)
. "$(dirname "$0")/lib/hermetic-header.sh"
R=${1:-$(cd "$(dirname "$0")/.." && pwd)}
fail=0; n=0
while IFS= read -r f; do
  fm=$(sed 's|@RESEARCH_DIR@|/x|g' "$f" | awk '/^---$/{c++;next} c==1')
  echo "$fm" | grep -q '^context: *fork' || continue
  n=$((n+1))
  dis=$(echo "$fm" | grep '^disallowed-tools:')
  allow=$(echo "$fm" | grep '^allowed-tools:')
  for t in Edit Write; do
    echo "$dis" | grep -qw "$t" ||
      { echo "FAIL: $f: disallowed-tools lacks $t"; fail=1; }
  done
  echo "$allow" | grep -qE '(^|[ :])Bash( |$)' &&
    { echo "FAIL: $f: allowed-tools has bare Bash"; fail=1; }
done < <(find "$R/modules" -name 'SKILL.md.in')
[ "$n" -gt 0 ] || { echo "FAIL: no fork skill found"; fail=1; }
[ $fail = 0 ] && echo "ok: $n fork skill(s) limited"
exit $fail
