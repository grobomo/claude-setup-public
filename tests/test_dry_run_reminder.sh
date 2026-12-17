#!/bin/bash
# Offline tests for tools/dry-run-reminder and the grader's dry-run
# warning (#1197). Temp git repo; PR body, say and board are fakes.
# S=path overrides the tool (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/dry-run-reminder"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      out: $OUT"; echo "      log: $(cat "$T/log")"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
L=$T/live; git init -q -b main "$L"; cd "$L" || exit 1
git commit -q --allow-empty -m base; OLD=$(git rev-parse HEAD)
git commit -q --allow-empty -m "#21 good card (#201)"
git commit -q --allow-empty -m "#22 bad date (#202)"
git commit -q --allow-empty -m "#23 no pass rule (#203)"
git commit -q --allow-empty -m "#24 no dry run (#204)"
NEW=$(git rev-parse HEAD)
mkdir "$T/b"
printf '## Plan\nx\nDry run until: 2026-12-20\nPass rule: no errors in log\nPass rule: 5+ lines a day\nDry run log: ~/.local/state/x/log\n\n## How to test\n' >"$T/b/201"
printf 'Dry run until: 2026-02-30\nPass rule: x\n' >"$T/b/202"
printf 'Dry run until: 2026-12-20\n' >"$T/b/203"
printf '## Plan\nnothing\n' >"$T/b/204"
printf '#!/bin/bash\ncat "%s/b/$1"\n' "$T" >"$T/body"
printf '#!/bin/bash\nprintf "SAY %%s :: %%s\\n" "$1" "$2" >>"%s/log"\n' "$T" >"$T/say"
printf '#!/bin/bash\nprintf "BOARD" >>"%s/log"; printf " [%%s]" "$@" >>"%s/log"; echo >>"%s/log"\n' "$T" "$T" "$T" >"$T/board"
chmod +x "$T/body" "$T/say" "$T/board"
export PR_BODY_CMD=$T/body SAY_CMD=$T/say BOARD_CMD=$T/board
export DRY_RUN_STATE=$T/st.json REPO=o/board PR_REPO=o/code
r() { OUT=$(python3 -I "$S" "$@" 2>&1); RC=$?; }
: >"$T/log"; r book "$OLD" "$NEW"
chk "book parses the field and books card 21" 'grep -q "21:2026-12-20" "$T/st.json"'
chk "book keeps the pass rules and log" 'grep -q "5+ lines a day" "$T/st.json" && grep -q "x/log" "$T/st.json"'
chk "bad date (30 Feb) books nothing, FAIL note on card 22" '! grep -q "\"22:" "$T/st.json" && grep -q "SAY .*22.*bad date" "$T/log"'
chk "missing Pass rule books nothing, FAIL note on card 23" '! grep -q "\"23:" "$T/st.json" && grep -q "SAY .*23.*Pass rule" "$T/log"'
chk "no field: card 24 ignored" '! grep -q "24" "$T/st.json" && ! grep -q "SAY .*24" "$T/log"'
chk "book exits 1 when a note was needed" '[ $RC = 1 ]'
: >"$T/log"; DRY_RUN_TODAY=2026-12-19 r due
chk "before the date: nothing filed" '[ ! -s "$T/log" ] && [ $RC = 0 ]'
DRY_RUN_TODAY=2026-12-20 r due
chk "on the date: one card with title, labels, rules" 'grep -c BOARD "$T/log" | grep -qx 1 && grep -q "Dry run over: #21 (from #201)" "$T/log" && grep -q "\[worker-ok\].*\[deploy\]\|\[deploy\].*\[worker-ok\]" "$T/log" && grep -q "Pass rule: no errors in log" "$T/log"'
DRY_RUN_TODAY=2026-12-25 r due
r book "$OLD" "$NEW"; DRY_RUN_TODAY=2026-12-25 r due
chk "idempotent: re-run and re-book file nothing more" '[ "$(grep -c BOARD "$T/log")" = 1 ]'
chk "booked once: one key for card 21" '[ "$(grep -c "\"21:2026-12-20\"" "$T/st.json")" = 1 ]'
# PR_BODY_CMD unset: the real gh command must carry -R OWNER/NAME (#952)
mkdir "$T/fb"
printf '#!/bin/bash\necho "gh $*" >>"%s/ghlog"\nif [ "$1" = repo ]; then echo viewed/repo; else echo "Dry run until: 2026-12-21"; echo "Pass rule: r"; fi\n' "$T" >"$T/fb/gh"
chmod +x "$T/fb/gh"; : >"$T/ghlog"
OUT=$(unset PR_BODY_CMD; PR_REPO=o/code PATH=$T/fb:$PATH DRY_RUN_STATE=$T/st2.json python3 -I "$S" book "$OLD" "$NEW" 2>&1)
chk "no PR_BODY_CMD: gh pr view gets -R o/code" 'grep -q "gh pr view -R o/code --json body -q .body 201" "$T/ghlog"'
: >"$T/ghlog"
OUT=$(unset PR_BODY_CMD PR_REPO; PATH=$T/fb:$PATH DRY_RUN_STATE=$T/st3.json python3 -I "$S" book "$OLD" "$NEW" 2>&1)
chk "no PR_REPO either: -R comes from gh repo view" 'grep -q "gh pr view -R viewed/repo --json" "$T/ghlog"'
printf '#!/bin/bash\nexit 1\n' >"$T/fb/gh"; : >"$T/ghlog"
OUT=$(unset PR_BODY_CMD PR_REPO; PATH=$T/fb:$PATH DRY_RUN_STATE=$T/st4.json python3 -I "$S" book "$OLD" "$NEW" 2>&1); RC=$?
chk "no repo at all: message, exit 1, no bare -R" 'grep -q "no PR repo" <<<"$OUT" && [ $RC = 1 ]'
# grader warning
printf '+DRY_RUN=1\n' >"$T/d1"; printf '+echo hello\n' >"$T/d2"
printf 'Dry run until: 2026-12-20\n' >"$T/bw"; printf 'plain\n' >"$T/bn"; echo tools/x >"$T/f"
g() { OUT=$(python3 -I "$D/tools/grade-worker-pr" --diff "$1" --body "$2" --files "$T/f" 2>&1); }
g "$T/d1" "$T/bn"; chk "grader warns: dry-run flag, no field" 'grep -q "warning: the diff adds a dry-run" <<<"$OUT"'
g "$T/d1" "$T/bw"; chk "grader quiet when the field is there" '! grep -q "warning: the diff adds a dry-run" <<<"$OUT"'
g "$T/d2" "$T/bn"; chk "grader quiet without a dry-run flag" '! grep -q "warning: the diff adds a dry-run" <<<"$OUT"'
echo "passed $P, failed $F"; [ "$F" = 0 ]
