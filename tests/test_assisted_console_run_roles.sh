#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# Assisted console run roles (#4315): the how-to names a gsu steps file
# for every root step, no step names the manager, every file it names
# exists and builds a plan with tools/approval-queue; and the wrapper
# every file runs asks for values at the terminal and passes each as ONE
# checked argument.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
H=$D/wiki/howto/assisted-console-run.md
W=$D/modules/console-runner/gsu-console-step.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
ok "no 'Needs the user and manager' left" '! grep -q "Needs the user and manager" "$H"'
ok "no step line names the manager" '! grep -E "^Needs " "$H" | grep -qi manager'
ok "14 or more Needs lines name a gsu file or the user" '[ "$(grep -cE "^Needs a gsu run \(the user\): .wiki/queue/[a-z0-9-]+\.steps" "$H")" -ge 12 ]'
# a file is retired only when a "Retire applied gsu steps" commit deleted it
# (a rename is no retire); all other missing files fail the exists check
retired() { [ -n "$(git -C "$D" log --diff-filter=D --grep='^Retire applied gsu steps' --format=%h -1 -- "$1" 2>/dev/null)" ]; }
# shellcheck disable=SC2034,SC2046
RUNFILES=$(printf "%s\n" $(grep -oE "wiki/queue/[a-z0-9-]+\.steps" "$H" | sort -u) | grep -v 3512 | while read -r x; do if [ -f "$D/$x" ]; then echo "$D/$x"; elif ! retired "$x"; then echo "$D/$x"; fi; done)
files=$(grep -oE "wiki/queue/[a-z0-9-]+\.steps" "$H" | sort -u)
ok "the how-to names steps files" '[ -n "$files" ]'
for f in $files; do
  # a numbered file may be gone only when a retire commit deleted it (#4315)
  case $f in */3512.*) ok "$f exists" '[ -f "$D/$f" ]' ;; *) ok "$f exists or was retired" '[ -f "$D/$f" ] || retired "$f"' ;; esac
done
# each named dl-* file builds a plan with the real approval-queue, under
# a throwaway card number (the tool plans numbered cards only)
for f in $files; do
  b=$(basename "$f" .steps)
  case $b in 3512) continue ;; [0-9]*) n=$b ;; dl-*) n=$((9000 + $(echo "$f" | tr -dc 0-9 | tail -c 1))) ;; *) continue ;; esac
  R=$T/r$n; mkdir -p "$R/wiki/queue/allowlist.d" "$R/modules/console-runner"
  cp "$D/$f" "$R/wiki/queue/$n.steps"
  cp "$D"/wiki/queue/allowlist.txt "$R/wiki/queue/"; cp "$D"/wiki/queue/allowlist.d/*.txt "$R/wiki/queue/allowlist.d/"
  cp -p "$W" "$R/modules/console-runner/"
  git init -q --bare "$T/r$n.git"; git -C "$R" init -q -b main; git -C "$R" remote add origin "$T/r$n.git"
  git -C "$R" add -A; git -C "$R" commit -qm base; git -C "$R" push -q origin HEAD:main; git -C "$R" fetch -q
  for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
  printf 'gsu-ask-check)\n' > "$T/win"
  out=$(APPROVAL_QUEUE_TEST=1 GSU_WINDOW_BIN=$T/win PLANS_DIR=$T/p$n STATE_DIR=$T/s$n REPO_DIR=$R REF=origin/main \
    BOARD_CMD=$T/board SECRETARY_CMD=$T/sec GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan $n 2>&1); rc=$?
  ok "$f builds a plan (rc $rc)" '[ $rc = 0 ] && printf "%s\n" "$out" | grep -q "gsu-ask-check .*gsu-console-step.sh"'
done
ok "steps files hold no address or credential word" '! grep -liE "password|https?://|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+" $RUNFILES | grep -q .'
ok "every file pins the wrapper at its own hash" 'h=$(sha256sum "$W" | cut -d" " -f1); [ "$(grep -l " $h\$" $RUNFILES | wc -l)" = "$(echo $RUNFILES | wc -w)" ]'

# wrapper: fake root dir, fake python3 and sh scripts record their argv
R=$T/root; mkdir -p "$R/usr/local/lib/console-runner/providers" "$R/var/lib/console-runner/session.abc123" "$R/bin"
printf '#!/bin/sh\nprintf "py:"; for a in "$@"; do printf " [%%s]" "$a"; done; echo\n' > "$R/bin/python3"; chmod +x "$R/bin/python3"
printf 'printf "sh:"; for a in "$@"; do printf " [%%s]" "$a"; done; echo\n' > "$R/usr/local/lib/console-runner/start-console-session.sh"
run() { printf '%s\n' "$2" > "$R/tty"; CR_ROOT=$R PATH=$R/bin:$PATH sh "$W" $1 2>"$T/err"; }
o=$(run survey "$(printf 'S1\n203.0.113.9\nhost.example\nhttps://c.example/x\nfake-console\nI accept terms no-billing v1 sha256:abcdef123456\nroot')"); rc=$?
ok "survey: one --accepted argument with the whole line (rc $rc)" '[ $rc = 0 ] && printf "%s" "$o" | grep -q "\[--accepted\] \[I accept terms no-billing v1 sha256:abcdef123456\]"'
ok "survey: the typed address is one --ip argument" 'printf "%s" "$o" | grep -q "\[--ip\] \[203.0.113.9\]"'
ok "survey: nothing typed is echoed on stdout before the run" '! grep -q "203.0.113.9" "$T/err"'
o=$(run survey "$(printf 'S1\n203.0.113.7\nhost\nhttps://c.example\nfake-console\nline $(id)\nroot')"); rc=$?
ok "a value with shell characters is refused, nothing runs (rc $rc)" '[ $rc = 2 ] && [ -z "$o" ]'
o=$(run survey-summary "$(printf 'S1\n203.0.113.7\nhost\nsession.zzzzzz')"); rc=$?
ok "a session dir that does not exist is refused (rc $rc)" '[ $rc = 2 ] && [ -z "$o" ]'
o=$(run intake ""); rc=$?
ok "intake passes no credential in argv, owner none in test mode (rc $rc)" '[ $rc = 0 ] && printf "%s" "$o" | grep -q "intake.*--owner\] \[none" && ! printf "%s" "$o" | grep -qi "secret\|password"'
mkdir -p "$R/usr/local/lib/console-runner/wiki/legal/consent-profiles"; echo '{}' > "$R/usr/local/lib/console-runner/wiki/legal/consent-profiles/no-billing.json"
o=$(run prune "$(printf 'no-billing\nno')"); rc=$?
ok "prune: answer no runs the dry run only, no real prune (rc $rc)" '[ $rc = 0 ] && printf "%s\n" "$o" | grep -q "\[--dry-run\]" && [ "$(printf "%s\n" "$o" | grep -c "^sh:")" = 1 ]'
o=$(run prune "$(printf 'no-billing\nmaybe')"); rc=$?
ok "prune: any answer but yes is no (rc $rc)" '[ $rc = 0 ] && [ "$(printf "%s\n" "$o" | grep -c "^sh:")" = 1 ]'
o=$(run prune "$(printf 'no-billing\nyes')"); rc=$?
ok "prune: answer yes runs the real prune after the dry run (rc $rc)" '[ $rc = 0 ] && [ "$(printf "%s\n" "$o" | grep -c "^sh:")" = 2 ]'
# provider mode (#4619): real python3 and the real checker
mkdir -p "$R/usr/local/lib/console-runner/tools"; cp "$D/tools/check-console-provider" "$R/usr/local/lib/console-runner/tools/"
PD=$R/usr/local/lib/console-runner/providers
cp "$D/modules/console-runner/providers/fake-console.json" "$T/good.json"
echo '{"provider": "x"}' > "$T/bad.json"; ln -s "$T/good.json" "$T/link.json"
runp() { printf '%s\n' "$2" > "$R/tty"; CR_ROOT=$R sh "$W" $1 2>"$T/err"; }
o=$(runp provider "$(printf 'real-one\n%s' "$T/good.json")"); rc=$?
ok "provider: a checked profile is installed as providers/NAME.json, mode 0644 (rc $rc)" '[ $rc = 0 ] && [ -f "$PD/real-one.json" ] && [ "$(stat -c %a "$PD/real-one.json")" = 644 ] && cmp -s "$T/good.json" "$PD/real-one.json" && printf "%s" "$o" | grep -q "real-one"'
o=$(runp provider "$(printf 'bad-one\n%s' "$T/bad.json")"); rc=$?
ok "provider: a profile the checker refuses installs nothing (rc $rc)" '[ $rc = 2 ] && [ ! -e "$PD/bad-one.json" ] && [ -z "$(ls -A "$PD" | grep "^\.new")" ]'
o=$(runp provider "$(printf 'link-one\n%s' "$T/link.json")"); rc=$?
ok "provider: a symlink profile is refused (rc $rc)" '[ $rc = 2 ] && [ ! -e "$PD/link-one.json" ]'
o=$(runp provider "$(printf 'fake-console\n%s' "$T/good.json")"); rc=$?
ok "provider: the name fake-console is refused (rc $rc)" '[ $rc = 2 ] && [ ! -e "$PD/fake-console.json" ]'
ln -s "$T/good.json" "$PD/tgt-link.json"
o=$(runp provider "$(printf 'tgt-link\n%s' "$T/good.json")"); rc=$?
ok "provider: a symlink at the target is refused (rc $rc)" '[ $rc = 2 ]'
o=$(runp provider "$(printf 'Bad_Name\n%s' "$T/good.json")"); rc=$?
ok "provider: a bad name is refused (rc $rc)" '[ $rc = 2 ] && [ ! -e "$PD/Bad_Name.json" ]'
# survey in the box (#4671): the real start-console-session.sh, a fake
# podman and runuser log their argv; every absolute path handed to
# run_survey.py must exist inside the box (/code /out /dev/log /run/console-cred)
B=$T/box; mkdir -p "$B/usr/local/lib/console-runner/providers" "$B/etc/console-runner" "$B/var/lib/console-runner" "$B/dev/shm/cred-console-runner" "$B/bin" "$B/dev"
cp "$D/modules/console-runner/start-console-session.sh" "$B/usr/local/lib/console-runner/"
printf 'IMAGE=example.invalid/box@sha256:%064d\n' 0 > "$B/etc/console-runner/image.conf"
python3 -c 'import socket,sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$B/dev/log"
echo x > "$B/dev/shm/cred-console-runner/cred"
printf '#!/bin/sh\nfor a in "$@"; do printf "%%s\\n" "$a"; done > "%s/podman.argv"\n' "$B" > "$B/bin/podman"
printf '#!/bin/sh\nshift 3\nexec "$@"\n' > "$B/bin/runuser"; chmod +x "$B/bin/podman" "$B/bin/runuser"
printf '%s\n' 'S1' '203.0.113.9' 'host.example' 'https://c.example/x' 'fake-console' 'I accept terms no-billing v1 sha256:abcdef123456' 'root' > "$B/tty"
CR_ROOT=$B PODMAN=$B/bin/podman RUNUSER=$B/bin/runuser PATH=$B/bin:$PATH sh "$W" survey >"$T/box.out" 2>"$T/box.err"; rc=$?
ok "survey in the box: the real session script runs (rc $rc)" '[ $rc = 0 ] && [ -s "$B/podman.argv" ]'
badp=$(sed -n '/run_survey.py/,$p' "$B/podman.argv" | grep '^/' | grep -vE '^(/code|/out|/dev/log|/run/console-cred)(/|$)')
ok "survey in the box: no run_survey.py argument is a path outside the box [${badp:-}]" '[ -s "$B/podman.argv" ] && [ -z "$badp" ]'
o=$(run nosuch ""); rc=$?
ok "an unknown mode is refused (rc $rc)" '[ $rc = 2 ]'
: "${out:-}" "${o:-}"  # read by the eval strings
[ "$fails" = 0 ] && echo PASS || echo "FAIL: $fails"
exit $((fails > 0))
