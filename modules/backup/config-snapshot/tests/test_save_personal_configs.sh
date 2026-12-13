#!/usr/bin/env bash
# Checks are strings run later by eval (shellcheck cannot see inside).
# shellcheck disable=SC2016,SC2034
# Tests for save-personal-configs.py.
# Offline tests always run (fake home folder). Online tests run only when
# SNAPSHOT_TEST_REPO=OWNER/REPO is set: they make real commits on a throwaway
# branch "snapshot-test" (created from main, deleted at the end).
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
S=${1:-$HERE/save-personal-configs.py}
[ -f "$S" ] || { echo "FATAL: script not found: $S"; exit 1; }
REAL_HOME=$HOME
GH_BIN=${GH_BIN:-$REAL_HOME/.local/bin/gh}; export GH_BIN
export GH_CONFIG_DIR=${GH_CONFIG_DIR:-$REAL_HOME/.config/gh}
T=$(mktemp -d); FH=$T/home; LR=$T/snap
# Clean up even when interrupted (Lesson 28).
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; fail=$((fail+1)); return 1; fi; }
run() { HOME=$FH python3 -I "$S" --local-root "$LR" "$@" 2>&1; }

mkdir -p "$FH/.claude/skills/mine" "$FH/.claude/skills/synced/abc/builtin" "$FH/.claude/projects/x"
echo '{"tui": "default"}' > "$FH/.claude/settings.json"
echo "# my rules" > "$FH/.claude/CLAUDE.md"
echo "my skill" > "$FH/.claude/skills/mine/SKILL.md"
echo "built-in" > "$FH/.claude/skills/synced/abc/builtin/SKILL.md"
echo "secret chat" > "$FH/.claude/projects/x/chat.jsonl"

# --- offline ---
out=$(run --dry-run); rc=$?
check "1 dry run copies the listed configs" '[ $rc -eq 0 ] && [ -f $LR/claude/settings.json ] && [ -f $LR/claude/CLAUDE.md ] && [ -f $LR/claude/skills/mine/SKILL.md ]'
check "2 skips skills/synced and chats" '[ ! -e $LR/claude/skills/synced ] && ! grep -rq "secret chat" $LR'
rm "$FH/.claude/skills/mine/SKILL.md"
out=$(run --dry-run)
check "3 file deleted at source -> removed from snapshot" '[ ! -e $LR/claude/skills/mine ]'
echo "token ghp_$(printf 'a%.0s' $(seq 36))" >> "$FH/.claude/CLAUDE.md"
out=$(run --dry-run); rc=$?
check "4 GitHub token blocks (exit 3)" '[ $rc -eq 3 ] && [[ "$out" == *"GitHub token"* ]]'
echo "# my rules" > "$FH/.claude/CLAUDE.md"; echo "mail me: someone@realmail.test.com" >> "$FH/.claude/CLAUDE.md"  # test-only fake value (scanner must block it)
out=$(run --dry-run); rc=$?
check "5 email address blocks" '[ $rc -eq 3 ] && [[ "$out" == *"email address"* ]]'
echo "# my rules" > "$FH/.claude/CLAUDE.md"; echo "Co-Authored-By: Claude <noreply@anthropic.com>; ip 203.0.113.5" >> "$FH/.claude/CLAUDE.md"
out=$(run --dry-run); rc=$?
check "6 noreply email and documentation IP allowed" '[ $rc -eq 0 ]'
echo "server 198.18.7.9" >> "$FH/.claude/CLAUDE.md"  # test-only fake value (scanner must block it)
out=$(run --dry-run); rc=$?
check "7 real-looking IP blocks" '[ $rc -eq 3 ] && [[ "$out" == *"IP address"* ]]'
echo "# my rules" > "$FH/.claude/CLAUDE.md"
out=$(HOME=$FH SNAPSHOT_REPO='' python3 -I "$S" --local-root "$LR" 2>&1); rc=$?
check "8 no repo given: usage error (exit 2)" '[ $rc -eq 2 ]'
printf '{"p": ["Read(/%s/.x)", "%sny/y", "%s"]}\n' "$FH" "$FH" "$FH" > "$FH/.claude/settings.json"
out=$(run --dry-run); rc=$?
check "8b home path written as ~, longer names untouched" '[ $rc -eq 0 ] && ! grep -qF "\"$FH/" $LR/claude/settings.json && grep -qF "Read(/~/.x)" $LR/claude/settings.json && grep -qF "\"~\"" $LR/claude/settings.json && grep -qF "${FH}ny/y" $LR/claude/settings.json'
echo '{"host": "mybox-77"}' > "$FH/.claude/settings.json"  # test-only fake value (scanner must block it)
out=$(PII_DENYLIST='mybox-77' run --dry-run); rc=$?  # test-only fake value (scanner must block it)
check "8c deny-list word blocks (exit 3), value not printed" '[ $rc -eq 3 ] && [[ "$out" == *"deny-list entry 1"* ]] && [[ "$out" != *"mybox-77"* ]]'
echo '{"host": "mybox-778"}' > "$FH/.claude/settings.json"  # test-only fake value (longer word: must pass)
out=$(PII_DENYLIST='mybox-77' run --dry-run); rc=$?
check "8d longer word not blocked (whole words only)" '[ $rc -eq 0 ]'

# --- path map (card #49) ---
mkdir -p "$FH/.bashrc.d" "$LR/notes"; echo '{"tui": "default"}' > "$FH/.claude/settings.json"
echo "set -g status off" > "$FH/.tmux.conf"; echo "alias x=y" > "$FH/.bashrc.d/personal.sh"
echo "module file" > "$FH/.bashrc.d/claude-sudo-window-commands.sh"; echo "keep" > "$LR/notes/other.txt"
out=$(run --dry-run); rc=$?
check "8e map: tmux.conf and bashrc.d/personal.sh saved at their targets" '[ $rc -eq 0 ] && grep -qx "set -g status off" $LR/tmux.conf && grep -qx "alias x=y" $LR/bashrc.d/personal.sh'
check "8f module-installed bashrc.d file not saved; unrelated files kept" '[ ! -e $LR/bashrc.d/claude-sudo-window-commands.sh ] && grep -qx keep $LR/notes/other.txt'
rm "$FH/.tmux.conf"; out=$(run --dry-run)
check "8g source removed -> its snapshot copy removed, others kept" '[ ! -e $LR/tmux.conf ] && [ -f $LR/bashrc.d/personal.sh ] && [ -f $LR/claude/settings.json ]'
# --- online (real commits on a throwaway branch) ---
if [ -n "${SNAPSHOT_TEST_REPO:-}" ]; then
  R=$SNAPSHOT_TEST_REPO; B=snapshot-test; RP=personal/test-snapshot
  api() { "$GH_BIN" api "$@"; }
  MAIN=$(api "repos/$R/git/ref/heads/main" --jq .object.sha)
  api -X DELETE "repos/$R/git/refs/heads/$B" >/dev/null 2>&1
  api -X POST "repos/$R/git/refs" -f ref="refs/heads/$B" -f sha="$MAIN" >/dev/null
  outside() { api "repos/$R/git/trees/$B?recursive=1" --jq "[.tree[] | select(.type==\"blob\") | select(.path|startswith(\"$RP/\")|not) | .sha] | join(\",\")"; }
  head() { api "repos/$R/git/ref/heads/$B" --jq .object.sha; }
  OUT0=$(outside)
  echo "mine" > "$FH/.claude/skills/mine/SKILL.md"
  out=$(run --repo "$R" --branch "$B" --repo-path "$RP"); rc=$?
  check "9 first run commits" '[ $rc -eq 0 ] && [[ "$out" == *"committed 3 change"* ]]'
  H1=$(head)
  out=$(run --repo "$R" --branch "$B" --repo-path "$RP"); rc=$?
  check "10 second run: no changes, no commit" '[ $rc -eq 0 ] && [[ "$out" == *"no changes"* ]] && [ "$(head)" = "$H1" ]'
  echo '{"tui": "fullscreen"}' > "$FH/.claude/settings.json"
  out=$(run --repo "$R" --branch "$B" --repo-path "$RP")
  check "11 one file changed: one-file commit" '[[ "$out" == *"committed 1 change"*"settings.json"* ]]'
  rm "$FH/.claude/skills/mine/SKILL.md"
  out=$(run --repo "$R" --branch "$B" --repo-path "$RP")
  check "12 deleted file is deleted in the repo" '[[ "$out" == *"SKILL.md(-)"* ]] && ! api "repos/$R/contents/$RP/claude/skills/mine/SKILL.md?ref=$B" >/dev/null 2>&1'
  check "13 files outside the snapshot folder untouched" '[ "$(outside)" = "$OUT0" ]'
  api -X DELETE "repos/$R/git/refs/heads/$B" >/dev/null && echo "(throwaway branch deleted)"
else
  echo "SKIP  online tests (set SNAPSHOT_TEST_REPO=OWNER/REPO)"
fi

LR2=$T/envroot
out=$(HOME=$FH SNAPSHOT_LOCAL_ROOT=$LR2 python3 -I "$S" --dry-run 2>&1); rc=$?
check "15 SNAPSHOT_LOCAL_ROOT (env) picks the snapshot folder" '[ $rc -eq 0 ] && [ -f $LR2/claude/settings.json ]'
check "16 private wiki scan: secrets only (IP, name allowed; token blocked)" 'PII_DENYLIST=mybox-77 python3 -I -c "
import importlib.util as u,sys
s=u.spec_from_file_location(\"m\",sys.argv[1]); m=u.module_from_spec(s); s.loader.exec_module(m)
ok={\"a.md\": b\"host mybox-77 at 198.18.7.9\"}
assert m.scan(ok, secrets_only=True)==[] and m.scan(ok)!=[]
bad={\"b.md\": b\"ghp_\"+b\"a\"*36}
assert m.scan(bad, secrets_only=True)==[\"b.md:1: GitHub token\"]
" "$S"'
mkdir -p "$T/pp"; printf '10.0.0.2=amy\n' > "$T/pp/wg-people"
check "17 names files go to people/, missing ones skipped (#238)" 'SNAPSHOT_PEOPLE_FILES="$T/pp/wg-people:$T/pp/none" python3 -I -c "
import importlib.util as u,sys
s=u.spec_from_file_location(\"m\",sys.argv[1]); m=u.module_from_spec(s); s.loader.exec_module(m)
f=m.people_files(); assert f=={\"wg-people\": b\"10.0.0.2=amy\\n\"}, f
src=open(sys.argv[1]).read(); assert \"commit_folder(a.repo, a.branch, \\\"people\\\", pfiles\" in src and \"scan(pfiles, secrets_only=True)\" in src
" "$S"'
echo "---"; echo "passed $pass, failed $fail"
rm -rf "$T"
[ $fail -eq 0 ]
