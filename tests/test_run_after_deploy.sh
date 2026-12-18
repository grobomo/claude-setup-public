#!/bin/bash
# Offline tests for tools/run-after-deploy (#1216). A temp git repo
# is the live tree; PR body, say and card filer are fakes that log.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/run-after-deploy"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      log: $(cat "$T/log")"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
L=$T/live; git init -q -b main "$L"; cd "$L" || exit 1
mkdir tests tools
printf 'echo ran-ok >>"%s/ran"\n' "$T" >tests/t_ok.sh
printf 'seq 1 30; echo boom; exit 3\n' >tests/t_bad.sh
printf '#!/bin/bash\necho "listed $*" >>"%s/ran"\n' "$T" >tools/listed.sh
printf '#!/bin/bash\necho "unlisted" >>"%s/ran"\n' "$T" >tools/unlisted.sh
chmod +x tools/*.sh
git add -A; git commit -qm base; OLD=$(git rev-parse HEAD)
for i in 1 2 3 4 5; do git commit -q --allow-empty -m "#$i card (#10$i)"; done
NEW=$(git rev-parse HEAD)
mkdir "$T/b"
cat >"$T/b/101" <<'B'
## Plan
x
## After deploy:
- `bash tests/t_ok.sh`
- `tools/listed.sh --fast one`
- `tools/unlisted.sh`
- `bash tests/t_ok.sh; rm -rf tests`
- `curl -s http://127.0.0.1:9/`

## How to test
B
printf 'After deploy: bash tests/t_bad.sh\n' >"$T/b/102"
printf '## Plan\nno field\n' >"$T/b/103"
printf 'After deploy: bash tests/t_ok.sh\n' >"$T/b/104"
printf 'After deploy: tools/listed.sh /etc/passwd\n' >"$T/b/105"
printf '#!/bin/bash\ncat "%s/b/$1"\n' "$T" >"$T/body"
printf '#!/bin/bash\nprintf "SAY %%s :: %%s\\n" "$1" "$2" >>"%s/log"\n' "$T" >"$T/say"
cat >"$T/card" <<C
#!/bin/bash
touch "$T/cards"
if [ "\$1" = list ]; then cat "$T/cards"; exit 0; fi
echo "CARD \$2" >>"$T/log"; echo "\$2" >>"$T/cards"
C
chmod +x "$T/body" "$T/say" "$T/card"
printf '# c\ntools/listed.sh\n' >"$T/allow"
export PR_BODY_CMD=$T/body SAY_CMD=$T/say CARD_CMD=$T/card ALLOWLIST=$T/allow
export REPO=o/board PR_REPO=o/code STATE_DIR=$T/state
: >"$T/log"; OUT=$("$S" "$OLD" "$NEW" 2>&1); RC=$?
chk "allowed lines run: test and listed script with args" 'grep -qx ran-ok $T/ran && grep -qx "listed --fast one" $T/ran'
chk "unlisted script and shell chars skipped, not run" '! grep -q unlisted $T/ran && [ -d tests ] && grep -q "tools/unlisted.sh: skipped: not bash tests" $T/log && grep -q "skipped: shell characters" $T/log && grep -q "curl.*skipped" $T/log'
chk "skips do not fail a run: pass note, no card" 'grep -q "^SAY o/board#1 :: After deploy passed (PR o/code#101)" $T/log && ! grep -q "^CARD.*#1 " $T/log'
chk "failure: last 20 lines + one deploy card" 'grep -q "^SAY o/board#2 :: After deploy FAILED" $T/log && grep -q "boom" $T/log && grep -qx 12 $T/log && ! grep -qx 11 $T/log && [ $(grep -c "^CARD After deploy failed: #2 (PR #102)$" $T/log) = 1 ]'
chk "no field: silent, empty snapshot" '! grep -q "#3 " $T/log && [ ! -s $STATE_DIR/after-deploy/103.txt ] && echo "$OUT" | grep -q "#103.*no After deploy lines"'
chk "args: absolute path refused" 'grep -q "#5 ::" $T/log && grep -q "argument .*/etc/passwd.* is not a plain word" $T/log'
chk "snapshot file written at first sight" 'grep -qx "bash tests/t_ok.sh" $STATE_DIR/after-deploy/104.txt'
printf 'After deploy: rm -rf tests\n' >"$T/b/104"
printf 'After deploy: bash tests/t_bad.sh\n' >"$T/b/102"
rm -f "$STATE_DIR"/after-deploy/104.done
: >"$T/ran"; : >"$T/log"; "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "edited body ignored: snapshot still runs, nothing removed" '[ -d tests ] && grep -qx ran-ok $T/ran && grep -q "#4 :: After deploy passed" $T/log'
chk "a finished PR is not run again" '! grep -q "#1 ::" $T/log && ! grep -q "listed" $T/ran'
rm -f "$STATE_DIR"/after-deploy/102.done; : >"$T/log"; "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "failed PR reported again: still one card (dedupe by title)" 'grep -q "#2 :: After deploy FAILED" $T/log && ! grep -q "^CARD" $T/log'
chk "exit 0 when reports went out" '[ $RC = 0 ]'
chk "both files are protected paths (CODEOWNERS)" 'out=$(CODEOWNERS_FILE="$D/.github/CODEOWNERS" "$D/tools/check-protected-paths" tools/run-after-deploy tools/after-deploy-allowlist.txt); [ $? = 1 ] && echo "$out" | grep -qx "protected: tools/run-after-deploy" && echo "$out" | grep -qx "protected: tools/after-deploy-allowlist.txt"'
echo "passed $P, failed $F"; [ $F = 0 ]
