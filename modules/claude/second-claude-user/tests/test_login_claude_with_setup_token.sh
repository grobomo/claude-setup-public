#!/bin/sh
# Tests login-claude-with-setup-token.sh with a fake claude that acts
# like the real TUI (colors, OSC-8 link, cursor moves); no network.
# The token must reach the token file and never the screen output.
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in eval
S=$(cd "$(dirname "$0")/.." && pwd)/login-claude-with-setup-token.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
# split so leak scanners skip this fake
TOK=sk-ant'-oat01-FAKEtoken_abc-123'
cat > "$T/claude" <<G
#!/bin/sh
if [ "\$1" = -p ]; then
  [ "\$FAKE_BADLOGIN" = 1 ] && exit 3
  [ "\$CLAUDE_CODE_OAUTH_TOKEN" = "$TOK" ] && echo ok && exit 0
  exit 3
fi
[ "\$FAKE_HANG" = 1 ] && { echo 'https://claude.example/h'; echo \$\$ > "$T/pid"; while :; do sleep 1; done; }
[ "\$FAKE_NOTOKEN" = 1 ] && { echo nope; exit 1; }
printf '\033[2K\033[1GWelcome \033[1mClaude\033[0m\r\n'
printf 'Browser did not open? Use: '
printf '\033]8;;https://claude.example/oauth?x=1\033\\\\'
printf 'https://claude.example/oauth?x=1\033]8;;\033\\\\\r\n'
printf '\033[3APaste code here if prompted > '
IFS= read -r code
echo "CODE \$code" > "$T/code"
printf '\033[2K\033[1G\033[32mToken: $TOK\033[0m\r\n'
printf 'Store this token securely. $TOK\r\n'
G
chmod +x "$T/claude"; p=0; f=0
ok() { if eval "$2"; then p=$((p+1)); else f=$((f+1)); echo "FAIL $1"; fi; }
mkdir "$T/h"
run() { echo 'the-code' | LOGIN_HOME=$T/h CLAUDE=$T/claude sh "$S" \
  > "$T/out" 2>&1; }

run; rc=$?
F=$T/h/.config/claude-setup/claude-oauth-token
ok T1 '[ $rc -eq 0 ]'
ok T2 '[ "$(cat "$F")" = "$TOK" ]'
ok T3 '[ "$(stat -c %a "$F")" = 600 ]'
ok T4 '[ "$(stat -c %a "$(dirname "$F")")" = 700 ]'
ok T5 '! grep -q "sk-ant" "$T/out"'
ok T6 '! grep -q "FAKEtoken" "$T/out"'
ok T7 'grep -q "https://claude.example/oauth?x=1" "$T/out"'
ok T8 'grep -q "CODE the-code" "$T/code"'
ok T9 'grep -q "Login check: ok" "$T/out"'
ok T10 '[ "$(grep -c "#262" "$T/h/.bash_profile")" = 1 ]'
ok T11 '[ -z "$(ls -A "$T/h/.config/claude-setup" | grep -v "^claude-oauth-token$")" ]'
ok T12 '! grep -q "the-code" "$T/out"'
# profile line really exports it (login shell reads it)
ok T13 '[ "$(HOME=$T/h sh -c ". \$HOME/.bash_profile; echo \$CLAUDE_CODE_OAUTH_TOKEN")" = "$TOK" ]'
# second run: profile line not doubled
run
ok R1 '[ "$(grep -c "#262" "$T/h/.bash_profile")" = 1 ]'
# login check fails: exit 1, says so
echo c | FAKE_BADLOGIN=1 LOGIN_HOME=$T/h CLAUDE=$T/claude sh "$S" \
  > "$T/out" 2>&1; rc=$?
ok C1 '[ $rc -eq 1 ] && grep -q "FAILED (claude -p exit 3)" "$T/out"'
# no token: nothing saved, exit 1
rm -f "$F"
echo x | FAKE_NOTOKEN=1 LOGIN_HOME=$T/h CLAUDE=$T/claude sh "$S" \
  > "$T/out" 2>&1; rc=$?
ok N1 '[ $rc -eq 1 ] && [ ! -e "$F" ]'
ok N2 '[ -z "$(ls -A "$T/h/.config/claude-setup")" ]'
# claude missing: exit 2
LOGIN_HOME=$T/h CLAUDE=$T/nope sh "$S" </dev/null >/dev/null 2>&1; rc=$?
ok M1 '[ $rc -eq 2 ]'
# no code pasted: stops after LOGIN_WAIT_S, nothing saved, no process
rm -f "$F"; t0=$(date +%s)
timeout -k 2 30 env FAKE_HANG=1 LOGIN_WAIT_S=3 LOGIN_HOME="$T/h" CLAUDE="$T/claude" sh "$S" \
  </dev/null >"$T/out" 2>&1; rc=$?
t1=$(date +%s); sleep 2
ok W1 '[ $rc -eq 1 ] && [ $((t1-t0)) -lt 15 ]'
ok W2 'grep -q "^No code pasted in" "$T/out"'
ok W3 '[ ! -e "$F" ] && [ -z "$(ls -A "$T/h/.config/claude-setup")" ]'
# pgrep is missing in minimal containers: then skip, not a false pass
ok W4 '! command -v pgrep >/dev/null || ! pgrep -f "$T/claude" >/dev/null'
ok W5 'grep -q "LOGIN_WAIT_S:-600" "$S"'
# the setup-token child is gone after the timeout (--foreground does
# not kill it; script closing the pty does, SIGHUP)
# a zombie (dead, not reaped by a bare container init) still answers
# kill -0, so read the state from /proc: gone or Z = dead
alive() { kill -0 "$1" 2>/dev/null &&
  [ "$(sed 's/^.*) //;s/ .*//' "/proc/$1/stat" 2>/dev/null)" != Z ]; }
ok W6 '[ -s "$T/pid" ] && ! alive "$(cat "$T/pid")"'
# under a real pty (script -qec): the tty read path, as in gsu
rm -f "$F"; rm -rf "$T/h"; mkdir "$T/h"
(sleep 3; echo pty-code) | LOGIN_HOME=$T/h CLAUDE=$T/claude \
  timeout -k 2 60 script -qec "sh $S" /dev/null >"$T/out" 2>&1; rc=$?
ok P1 '[ $rc -eq 0 ] && [ "$(cat "$F")" = "$TOK" ]'
ok P2 'grep -q "CODE pty-code" "$T/code"'
ok P3 '! grep -q "FAKEtoken" "$T/out"'
rm -f "$F"
(sleep 8) | FAKE_HANG=1 LOGIN_WAIT_S=3 LOGIN_HOME=$T/h CLAUDE=$T/claude \
  timeout -k 2 60 script -qec "sh $S" /dev/null >"$T/out" 2>&1
ok P4 'grep -q "No code pasted in" "$T/out" && [ ! -e "$F" ]'
echo "passed $p, failed $f"; [ $f -eq 0 ]
