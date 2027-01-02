#!/bin/bash
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #5051: research-gate (fixture summaries) and the research skill installer.
set -u
D=$(cd "$(dirname "$0")/.." && pwd); G=$D/research-gate; F=$D/tests/fixtures
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
g() { python3 -I "$G" "$@" 2>&1; }
chk "5 threads with links: passes" 'g $F/good.md | grep -q "research-gate: ok"'
chk "3 threads: fails, says so" 'out=$(g $F/three-threads.md); [ $? -ne 0 ] && [[ "$out" == *"need >= 5"* ]]'
mut() { sed "$1" $F/good.md > $T/m.md; }
mut 's/^Comments read: 112/Comments read: 0/'
chk "no comments read: fails" '! g $T/m.md >/dev/null'
mut '/^Not counted:/d'
chk "no Not counted line: fails" 'g $T/m.md | grep -q "Not counted"'
mut '/^Could not check:/d'
chk "no Could not check line: fails" 'g $T/m.md | grep -q "Could not check"'
mut 's/| monit | 1 | https[^|]*|/| monit | 1 | no link |/'
chk "tally row without link: fails" 'g $T/m.md | grep -q "has no link"'
mut 's/| monit | 1 |/| monit | 4 |/'
chk "count above distinct links: fails" 'g $T/m.md | grep -q "count 4 > 1"'
mut 's/^## Dissent/## Other/'
chk "no Dissent section: fails" 'g $T/m.md | grep -q "Dissent"'
{ cat $F/good.md; head -c 5000 /dev/zero | tr '\0' x; echo; } > $T/big.md
chk "over 4 KB: fails" 'g $T/big.md | grep -q "cap is 4096"'
chk "missing file: fails" '! g $T/none.md >/dev/null'
chk "no args: exit 2" 'python3 -I $G >/dev/null 2>&1; [ $? -eq 2 ]'
export RESEARCH_KEEP_DIR=$T/keep
chk "--keep saves the stdin file and gates it" 'out=$(g --keep my-slug < $F/good.md); [[ "$out" == *"-my-slug.md"* && "$out" == *"research-gate: ok" ]] && ls $T/keep | grep -q -- "-my-slug.md"'
chk "--keep of a 3-thread file still saves, exit 1" 'out=$(g --keep bad < $F/three-threads.md); [ $? -ne 0 ] && [[ "$out" == *"need >= 5"* ]] && ls $T/keep | grep -q -- "-bad.md"'
H=$T/h; mkdir -p $H
chk "installer renders the research skill" 'HOME=$H sh $D/install-research.sh >/dev/null && grep -q "research-gate" $H/.claude/skills/research/SKILL.md && ! grep -q "@RESEARCH_DIR@" $H/.claude/skills/research/SKILL.md'
chk "check-copies clean after install" 'HOME=$H sh $D/install-research.sh --check-copies'
chk "skill is a background sonnet fork with the 4 KB cap" 'grep -q "^model: sonnet" $H/.claude/skills/research/SKILL.md && grep -q "4096" $H/.claude/skills/research/SKILL.md'
[ $fail = 0 ] && echo "all ok"; exit $fail
