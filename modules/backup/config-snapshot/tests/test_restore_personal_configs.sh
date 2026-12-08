#!/bin/bash
# Tests for restore-personal-configs.py in a throwaway HOME.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd); R=${1:-$D/restore-personal-configs.py}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
S=$T/snap; mkdir -p "$S/claude/skills/demo" "$T/h"
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh ~/x/stop.sh"}]}]},"permissions":{"allow":["Read(/~/.local/state/a.txt)"]}}\n' > "$S/claude/settings.json"
printf 'See ~/notes for details.\n' > "$S/claude/CLAUDE.md"
printf -- '---\nname: demo\n---\nhello\n' > "$S/claude/skills/demo/SKILL.md"
echo "set -g status off" > "$S/tmux.conf"
run() { HOME=$T/h python3 -I "$R" --from "$S" "$@" 2>&1; }
out=$(run); rc=$?
check "1 dry run: lists 4 new files, writes nothing" '[ $rc -eq 0 ] && [ "$(grep -c "^would new" <<<"$out")" = 4 ] && [ ! -e $T/h/.claude ]'
out=$(run --apply); rc=$?
check "2 apply: files written" '[ $rc -eq 0 ] && [ -f $T/h/.claude/settings.json ] && [ -f $T/h/.claude/skills/demo/SKILL.md ]'
check "3 settings.json: ~/ back to the real home (hooks + Read rules)" 'grep -qF "sh $T/h/x/stop.sh" $T/h/.claude/settings.json && grep -qF "Read(/$T/h/.local/state/a.txt)" $T/h/.claude/settings.json && ! grep -qF "~/" $T/h/.claude/settings.json'
check "4 CLAUDE.md: copied as is (~ kept for humans); tmux.conf to ~/.tmux.conf" 'grep -qF "See ~/notes" $T/h/.claude/CLAUDE.md && grep -qx "set -g status off" $T/h/.tmux.conf'
check "5 settings.json is still valid JSON" 'python3 -c "import json,sys; json.load(open(sys.argv[1]))" $T/h/.claude/settings.json'
out=$(run --apply)
check "6 second run: nothing to restore" '[[ "$out" == "nothing to restore"* ]]'
echo "my local edit" > "$T/h/.claude/CLAUDE.md"
out=$(run --apply)
check "7 replace keeps the old file as .bak-TIME" '[[ "$out" == *"replace: ~/.claude/CLAUDE.md"* ]] && grep -qx "my local edit" $T/h/.claude/CLAUDE.md.bak-* && grep -qF "See ~/notes" $T/h/.claude/CLAUDE.md'
out=$(HOME=$T/h python3 -I "$R" --from "$T/none" 2>&1); rc=$?
check "8 snapshot missing: exit 2" '[ $rc -eq 2 ]'
# round trip: save from home A (masks A as ~), restore into home A again
A=$T/a; mkdir -p "$A/.claude/skills/k"
printf '{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"sh %s/claude-setup/x.sh"}]}]},"tui":"default"}\n' "$A" > "$A/.claude/settings.json"
echo "# rules" > "$A/.claude/CLAUDE.md"; echo "skill" > "$A/.claude/skills/k/SKILL.md"
echo "set -g mouse on" > "$A/.tmux.conf"
cp -r "$A/.claude" "$T/orig"; cp "$A/.tmux.conf" "$T/orig.tmux"
HOME=$A python3 -I "$D/save-personal-configs.py" --local-root "$T/rt" --dry-run >/dev/null 2>&1
check "9 save masked the home path" '! grep -qF "$A" $T/rt/claude/settings.json && [ -f $T/rt/tmux.conf ]'
rm -rf "$A/.claude" "$A/.tmux.conf"
out=$(HOME=$A python3 -I "$R" --from "$T/rt" --apply 2>&1)
check "10 round trip: restored files identical to the originals" 'diff -r $T/orig $A/.claude >/dev/null && cmp -s $T/orig.tmux $A/.tmux.conf'
echo "---"; echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
