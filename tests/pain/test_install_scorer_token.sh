#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings
# #3703: install-scorer-token.sh writes the token 0600, never
# shows it, refuses bad input and symlinks, keeps an old file.
set -u
D=$(cd "$(dirname "$0")/../.." && pwd)
S=${S:-$D/modules/pain/scorer/install-scorer-token.sh}
umask 022
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
TOK=github_pat_FAKE0123456789abcdef
new() { rm -rf "$T/r"; mkdir -p "$T/r"; }
new
out=$(printf '%s\n' "$TOK" | ROOT=$T/r sh "$S" 2>&1); rc=$?
F=$T/r/etc/credstore/pain-scorer-github
ok "good token: rc 0" '[ $rc = 0 ]'
ok "file holds exactly the token" '[ "$(cat "$F")" = "$TOK" ] && [ "$(wc -c < "$F")" = "${#TOK}" ]'
ok "mode 0600" '[ "$(stat -c %a "$F")" = 600 ]'
ok "output has no token" '! printf %s "$out" | grep -q FAKE0123'
ok "script argv has no token" '! grep -q FAKE0123 "$S"'
for bad in "" "ghp_old" "github_pat_" 'github_pat_a b'; do
  new
  printf '%s\n' "$bad" | ROOT=$T/r sh "$S" >/dev/null 2>&1; rc=$?
  ok "bad input '$bad': rc 1, no file" '[ $rc = 1 ] && [ ! -e "$T/r/etc/credstore/pain-scorer-github" ]'
done
new; mkdir -p "$T/r/elsewhere" "$T/r/etc"; ln -s "$T/r/elsewhere" "$T/r/etc/credstore"
printf '%s\n' "$TOK" | ROOT=$T/r sh "$S" >/dev/null 2>&1; rc=$?
ok "credstore symlink: rc 1, nothing written" '[ $rc = 1 ] && [ -z "$(ls -A "$T/r/elsewhere")" ]'
new; mkdir -p "$T/r/etc/credstore"; : > "$T/r/victim"
ln -s "$T/r/victim" "$T/r/etc/credstore/pain-scorer-github"
printf '%s\n' "$TOK" | ROOT=$T/r sh "$S" >/dev/null 2>&1; rc=$?
ok "target symlink: rc 1, victim empty" '[ $rc = 1 ] && [ ! -s "$T/r/victim" ]'
new; mkdir -p "$T/r/etc/credstore"; printf 'github_pat_OLD' > "$T/r/etc/credstore/pain-scorer-github"
printf '\n' | ROOT=$T/r sh "$S" >/dev/null 2>&1; rc=$?
ok "empty input keeps old file" '[ $rc = 1 ] && [ "$(cat "$T/r/etc/credstore/pain-scorer-github")" = github_pat_OLD ]'
if [ "$(id -u)" != 0 ]; then
  printf '%s\n' "$TOK" | sh "$S" >/dev/null 2>&1; rc=$?
  ok "non-root without ROOT refused" '[ $rc = 1 ]'
fi
# pty: ^C at the hidden prompt must leave echo on
new; mkdir -p "$T/r"
cat > "$T/pty.py" <<'PY'
import os, pty, sys, time, termios
pid, fd = pty.fork()
if pid == 0:
    os.environ["ROOT"] = sys.argv[2]
    os.execvp("sh", ["sh", sys.argv[1]])
time.sleep(1.0)
os.write(fd, b"\x03")
time.sleep(1.0)
on = bool(termios.tcgetattr(fd)[3] & termios.ECHO)
try:
    os.waitpid(pid, 0)
except ChildProcessError:
    pass
print("ECHO_ON" if on else "ECHO_OFF")
PY
pty_out=$(timeout 20 python3 -I "$T/pty.py" "$S" "$T/r" 2>&1 | tail -1)
ok "^C at hidden prompt: echo back on" '[ "$pty_out" = ECHO_ON ]'
ok "echo off only on tty" 'grep -q "if \[ -t 0 \]" "$S" && grep -q "stty -echo" "$S"'
ok "refuses ROOT as root" 'grep -q "ROOT refused as root" "$S"'
[ $fails = 0 ] && echo "all ok" || { echo "$fails failed"; exit 1; }
