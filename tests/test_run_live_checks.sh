#!/bin/bash
# Offline tests for tools/run-live-checks (#1139). A temp git repo
# is the live tree; PR body, say and label are fakes that log.
# S=path overrides the script (mutation checks).
# shellcheck disable=SC2016,SC2034  # checks are eval strings
D=$(cd "$(dirname "$0")/.." && pwd)
S=${S:-"$D/tools/run-live-checks"}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
P=0; F=0
chk() { if eval "$2"; then echo "PASS  $1"; P=$((P+1))
  else echo "FAIL  $1"; echo "      log: $(cat "$T/log")"; F=$((F+1)); fi; }
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.org
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.org
L=$T/live; git init -q -b main "$L"; cd "$L" || exit 1
mkdir tests; echo 'needle' >app.txt
printf 'exit 0\n' >tests/t_ok.sh; printf 'echo boom; exit 3\n' >tests/t_bad.sh
git add -A; git commit -qm base; OLD=$(git rev-parse HEAD)
git commit -q --allow-empty -m "#11 pass card (#101)"
git commit -q --allow-empty -m "#12 fail card (#102)"
git commit -q --allow-empty -m "#13 none card (#103)"
git commit -q --allow-empty -m "#14 evil card (#104)"
git commit -q --allow-empty -m "no card subject"
NEW=$(git rev-parse HEAD)
echo 'tok=x' >secret.env  # untracked
echo secret.env >.git/info/exclude  # ignored: keeps its SKIP
mkdir "$T/b"
cat >"$T/b/101" <<'B'
## Plan
x
## Live check:
- `grep -q needle app.txt`
- `bash tests/t_ok.sh`
- test -f app.txt

## How to test
1. y
B
printf 'Live check: bash tests/t_bad.sh\n' >"$T/b/102"
printf '## Plan\nno checks here\n' >"$T/b/103"
cat >"$T/b/104" <<'B'
## Live check
Live check:
- rm -rf app.txt
- grep root /etc/passwd
- curl -s https://example.org/x
- bash tests/t_ok.sh; rm app.txt
- grep -f /etc/passwd app.txt
- curl -so out.txt http://127.0.0.1:9/
- curl -O http://127.0.0.1:9/x
- curl -c jar http://127.0.0.1:9/
- curl -D hdr http://127.0.0.1:9/
- curl -s http://127.0.0.1:9/ example.org/x
- grep -q tok secret.env
B
printf '#!/bin/bash\ncat "%s/b/$1"\n' "$T" >"$T/body"
printf '#!/bin/bash\nprintf "SAY %%s :: %%s\\n" "$1" "$2" >>"%s/log"\n' "$T" >"$T/say"
cat >"$T/card" <<C
#!/bin/bash
touch "$T/cards"
if [ "\$1" = list ]; then cat "$T/cards"; exit 0; fi
echo "CARD \$2" >>"$T/log"; echo "\$2" >>"$T/cards"
C
chmod +x "$T/body" "$T/say" "$T/card"
export PR_BODY_CMD=$T/body SAY_CMD=$T/say CARD_CMD=$T/card
export REPO=o/board PR_REPO=o/code STATE_DIR=$T/state
: >"$T/log"; OUT=$("$S" "$OLD" "$NEW" 2>&1); RC=$?
chk "pass: each check line quoted with (evidence 1), Evidence list" 'grep -q "^SAY o/board#11 :: \"ok grep -q needle app.txt\" (evidence 1)" $T/log && grep -q "^\"ok test -f app.txt\" (evidence 1)" $T/log && grep -q "^Evidence:$" $T/log && grep -q "^1\. /.*kept-output/.*\.txt" $T/log && ! grep -q "^CARD.*#11" $T/log'
chk "pass: no count wording" '! grep -q "passed after deploy\|check(s) ok" $T/log'
printf '#!/bin/bash\nexit 2\n' >"$T/say3"; chmod +x "$T/say3"
: >"$T/cards"; : >"$T/log"; SAY_CMD=$T/say3 "$S" "$OLD" "$NEW" >/dev/null 2>&1; RC3=$?
chk "fail with say refused: deploy card still filed, exit 1" 'grep -q "^CARD Live check failed: #12 (PR #102)$" $T/log && [ $RC3 = 1 ]'
: >"$T/cards"; : >"$T/log"; "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "fail: say has output tail and exit" 'grep -q "^SAY o/board#12 :: Live check FAILED after deploy (PR o/code#102)" $T/log && grep -q "boom" $T/log && grep -q "exit 3" $T/log'
chk "fail: one deploy card, no twin on rerun" '[ $(grep -c "^CARD Live check failed: #12 (PR #102)$" $T/log) = 1 ] && ! grep -q "^CARD.*#11" $T/log'
chk "no section: skipped, logged, silent on card" '! grep -q "#13" $T/log && echo "$OUT" | grep -q "#103.*no Live check section, skipped"'
chk "unsafe lines refused, nothing removed" '[ -f app.txt ] && [ $(grep -c "FAIL.*refused" $T/log) = 11 ] && ! ls out.txt x jar hdr 2>/dev/null && ! grep -q "tok=x" $T/log && grep -q "^CARD Live check failed: #14 " $T/log'
chk "untracked file refused by name" 'grep -q "FAIL grep -q tok secret.env: refused: grep only files tracked" $T/log'
chk "local curl with allowed flags accepted" 'printf "Live check: curl -sSf -m 2 http://127.0.0.1:9/\n" >"$T/b/c" && python3 -c "import importlib.machinery as m,sys;l=m.SourceFileLoader(\"r\",sys.argv[1]).load_module();sys.exit(l.allowed(\"curl -sSf -m 2 http://127.0.0.1:9/\")[0] is None)" "$S"'
A() { python3 -c "import importlib.machinery as m,sys;l=m.SourceFileLoader(\"r\",sys.argv[1]).load_module();sys.exit(l.allowed(sys.argv[2])[0] is None)" "$S" "$1"; }
for c in "grep -nf secret.env app.txt" "grep -ne x app.txt" "grep --file=x app.txt" "grep -A 3 x app.txt" "grep -Z x app.txt" "grep -q x"; do
  chk "grep refused: $c" '! A "$c"'
done
chk "grep accepted: -qF text app.txt" 'A "grep -qF text app.txt"'
chk "subject without card: ignored" '[ $(grep -c "^live check:" <<<"$OUT") = 4 ]'
chk "a failure: exit 0 (reports went out)" '[ $RC = 0 ]'
printf '#!/bin/bash\nsleep 5\n' >tests/t_slow.sh
printf 'Live check: bash tests/t_slow.sh\n' >"$T/b/101"
: >"$T/log"; CHECK_TEST_TIMEOUT=1 "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "timeout: counted as failure, names limit" 'grep -q "^SAY o/board#11 :: Live check FAILED" $T/log && grep -q "timeout (limit 1 s), not a test failure" $T/log'
# #1566: a test file outlives the short limit; curl-type keeps it
: >"$T/log"; CHECK_TIMEOUT=1 CHECK_TEST_TIMEOUT=30 "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "slow test file passes under the test-file limit" 'grep -q "^SAY o/board#11 :: \"ok bash tests/t_slow.sh\"" $T/log'
L() { python3 -c "import importlib.machinery as m,sys;l=m.SourceFileLoader(\"r\",sys.argv[1]).load_module();print(l.limit_for(sys.argv[2:]))" "$S" "$@"; }
chk "short limit for grep, long for bash/python3" '[ "$(CHECK_TIMEOUT=7 CHECK_TEST_TIMEOUT=9 L grep x f)" = 7 ] && [ "$(CHECK_TIMEOUT=7 CHECK_TEST_TIMEOUT=9 L bash tests/a.sh)" = 9 ]'
: >"$T/log"; OUT=$(REPO=bad BOARD_CONFIG=/nonexistent "$S" "$OLD" "$NEW" 2>&1); RC=$?
chk "no board repo: no bare #N said, exit 1" '! grep -q "^SAY" $T/log && [ $RC = 1 ] && echo "$OUT" | grep -q "not reported"'
# Real gh path (#1139 review): fake gh logs argv; no CARD_CMD,
# PR_BODY_CMD or CARD_REPO -> both calls carry an explicit -R.
mkdir "$T/fg"; cat >"$T/fg/gh" <<G
#!/bin/bash
echo "GH \$*" >>"$T/log"
[ "\$2" = view ] && printf 'Live check: bash tests/t_bad.sh\n'
exit 0
G
chmod +x "$T/fg/gh"
printf '#!/bin/bash\necho "BOARD $*" >>"%s/log"\n' "$T" >"$T/fakebin"; chmod +x "$T/fakebin"; export ROUTE_BOARD_CMD=$T/fakebin
: >"$T/log"; env -u CARD_CMD -u PR_BODY_CMD -u CARD_REPO PATH="$T/fg:$PATH" "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "gh list: -R board repo, deploy label" 'grep -q "^GH issue list -R o/board --label deploy --state open" $T/log'
chk "board add: Queued, deploy+worker-ok" 'grep -q "^BOARD add Queued Live check failed: #11 (PR #101) " $T/log && grep -q -e "- --label deploy --label worker-ok$" -e "^[^ ]* --label deploy --label worker-ok$" $T/log'
chk "gh body read: -R PR repo" 'grep -q "^GH pr view -R o/code --json body -q .body 102$" $T/log'
: >"$T/log"; OUT=$(env -u CARD_CMD -u CARD_REPO PATH="$T/fg:$PATH" "$S" "$OLD" "$NEW" 2>&1)
chk "card path never runs gh without -R" '! grep "^GH issue" $T/log | grep -qv -- "-R o/board"'
# #1211: rerun after a FAIL files no twin; a pass files none.
: >"$T/cards"; : >"$T/log"
"$S" "$OLD" "$NEW" >/dev/null 2>&1; "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "rerun: still one card per failed PR" '[ $(grep -c "^CARD Live check failed: #12 " $T/log) = 1 ]'
chk "pass: never a card" '! grep -q "^CARD.*#11 " $T/log'
# #1193: open ask kept; refused note on a pass is not a failure.
printf 'Live check: bash tests/t_ok.sh\n' >"$T/b/101"
printf '#!/bin/bash\n[ "$1" = o/board#11 ] && echo "<!-- ask: q1 -->"\nexit 0\n' >"$T/oa"
printf '#!/bin/bash\nprintf "SAY %%s :: %%s\\n" "$1" "$2" >>"%s/log"\nexit 2\n' "$T" >"$T/say2"
chmod +x "$T/oa" "$T/say2"
: >"$T/log"; OPEN_ASK_CMD=$T/oa "$S" "$OLD" "$NEW" >/dev/null 2>&1
chk "open ask: marker is the note's last line" '[ "$(grep -A3 "^SAY o/board#11 ::" $T/log | sed -n 2p | grep -q "^Evidence:$" && grep -A3 "^SAY o/board#11 ::" $T/log | tail -1)" = "<!-- ask: q1 -->" ]'
chk "no open ask: message unchanged" '[ "$(grep -A1 "^SAY o/board#12 ::" $T/log | grep -c "ask:")" = 0 ]'
git commit -q --allow-empty -m "#15 only pass (#105)"; P1=$(git rev-parse HEAD)
cp "$T/b/101" "$T/b/105"
OUT=$(SAY_CMD=$T/say2 "$S" "$NEW" "$P1" 2>&1); RC=$?
chk "pass + say refused: exit 0, logged" '[ $RC = 0 ] && echo "$OUT" | grep -q "card #15: note refused"'
git commit -q --allow-empty -m "#16 only fail (#106)"; P2=$(git rev-parse HEAD)
printf 'Live check: bash tests/t_bad.sh\n' >"$T/b/106"
SAY_CMD=$T/say2 "$S" "$P1" "$P2" >/dev/null 2>&1; RC=$?
chk "fail + say refused: exit 1" '[ $RC = 1 ]'
# --lint (#1306): bodies on stdin, refusals printed; grep and
# tracked test lines run on the tree, curl/bash/python3 never (#3122)
lint() { printf '%b' "$1" | "$S" --lint 2>&1; }
OUT=$(lint '## Live check:\n- `grep -q needle app.txt`\n- test -f app.txt\n'); RC=$?
chk "lint: allowed lines pass" '[ $RC = 0 ]'
OUT=$(lint 'Live check:\n- python3 -I tools/x.py --check\n- grep -z needle app.txt\n- test -f app.txt\n'); RC=$?
chk "lint: bad lines exit 1" '[ $RC = 1 ]'
chk "lint: python3 non-test is named" 'echo "$OUT" | grep -q "python3 is not an allowed check"'
chk "lint: grep bad flag is named" 'echo "$OUT" | grep -q "grep flag -z not allowed"'
chk "lint: allowed line not reported" '! echo "$OUT" | grep -q "test -f"'
OUT=$(lint '## Live check:\n<!-- hint -->\n\n## How to test\n1. x\n'); RC=$?
chk "lint: empty section refused" '[ $RC = 1 ] && echo "$OUT" | grep -q empty'
OUT=$(lint '## Plan\nnone\n'); RC=$?
chk "lint: no section passes" '[ $RC = 0 ]'
chk "lint: nothing was run" '[ -f app.txt ]'
lint 'Live check: test -f nope; rm app.txt\n' >/dev/null
chk "lint: shell line not run" '[ -f app.txt ]'
OUT=$(lint 'Live check:\n- grep -q absentpat app.txt\n'); RC=$?
chk "lint: absent grep pattern refused" '[ $RC = 1 ] && echo "$OUT" | grep -qF "FAIL grep -q absentpat app.txt (exit 1): fails on the PR tree"'
OUT=$(lint 'Live check:\n- grep -q needle app.txt\n'); RC=$?
chk "lint: present grep pattern passes" '[ $RC = 0 ]'
OUT=$(lint 'Live check:\n- test -f secret.env\n'); RC=$?
chk "lint: untracked test line skipped" '[ $RC = 0 ] && [ "$(echo "$OUT" | grep -c "^SKIP test -f secret.env: not tracked")" = 1 ]'
OUT=$(lint 'Live check:\n- test -f modules/clock/user-jobs.d/x\n'); RC=$?
chk "lint: untracked in-repo path is a FAIL" '[ $RC = 1 ] && [ "$(echo "$OUT" | grep -c "^FAIL test -f modules/clock/user-jobs.d/x: not in the PR tree")" = 1 ]'
OUT=$(lint 'Live check:\n- test -f '"$L"'/nope-3330\n'); RC=$?
chk "lint: absolute path still SKIP" '[ $RC = 0 ] && echo "$OUT" | grep -q "^SKIP test -f $L/nope-3330"'
OUT=$(lint 'Live check:\n- test -d tests\n'); RC=$?
chk "lint: folder with tracked file passes" '[ $RC = 0 ] && ! echo "$OUT" | grep -q "FAIL\|SKIP"'
mkdir -p "$T/curlbin"; printf '#!/bin/sh\ntouch "%s/curl-ran"\n' "$T" >"$T/curlbin/curl"; chmod +x "$T/curlbin/curl"
OUT=$(printf 'Live check:\n- curl -s http://127.0.0.1:9/x\n' | PATH="$T/curlbin:$PATH" "$S" --lint 2>&1); RC=$?
chk "lint: curl line not run" '[ $RC = 0 ] && [ ! -e "$T/curl-ran" ]'
chk "lint: fake curl works when run" 'PATH="$T/curlbin:$PATH" curl; [ -e "$T/curl-ran" ]'
echo "passed $P, failed $F"; [ $F = 0 ]
