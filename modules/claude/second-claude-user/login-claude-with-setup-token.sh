#!/bin/sh
# login-claude-with-setup-token.sh: give the CURRENT user a 1-year
# Claude login (`claude setup-token`, docs:
# https://code.claude.com/docs/en/authentication) without the token
# ever reaching the screen, a log, a command line or another user.
# Run as the worker, from a gsu plan (#262):
#   $ gsu-ask runuser -l USER -c /usr/local/libexec/claude-setup/login-claude-with-setup-token.sh
# What you see: only the https link lines. Open the link, approve,
# paste the code, Enter. gsu's run log saves the same filtered view.
# Result: token in ~/.config/claude-setup/claude-oauth-token (0600),
# exported as CLAUDE_CODE_OAUTH_TOKEN by one ~/.bash_profile line.
# Env (tests): CLAUDE (default claude), LOGIN_HOME (default the
# user's home from getent), LOGIN_CHECK (1 = run a
# one-call `claude -p` check, default 1), LOGIN_WAIT_S (seconds to
# wait for the code, default 600; then exit 1, nothing saved).
set -eu
umask 077
CLAUDE=${CLAUDE:-claude}
H=${LOGIN_HOME:-$(getent passwd "$(id -un)" | cut -d: -f6)}
if [ -z "$H" ] || [ ! -d "$H" ]; then echo "no home dir" >&2; exit 2; fi
D=$H/.config/claude-setup
F=$D/claude-oauth-token
mkdir -p "$D"; chmod 700 "$D"
RAW=$(mktemp "$D/.setup-token.XXXXXX")
WAIT=${LOGIN_WAIT_S:-600}
case $WAIT in ''|*[!0-9]*) echo "bad LOGIN_WAIT_S" >&2; exit 2;; esac
RCF=$(mktemp "$D/.rc.XXXXXX")
trap 'rm -f "$RAW" "$RCF"' EXIT INT TERM
command -v "$CLAUDE" >/dev/null 2>&1 ||
  { echo "claude not found" >&2; exit 2; }

echo "Open the link below, approve, then paste the code and press"
echo "Enter. Your typing is not shown here (on purpose)."
echo
# script(1) gives setup-token a real terminal; 1000 columns so the
# token is never wrapped. Raw output -> $RAW (0600); the screen gets
# only lines with https:// (filter below), token text masked anyway.
# Quote CLAUDE for the inner shell.
QC=$(printf "'%s'" "$(printf '%s' "$CLAUDE" | sed "s/'/'\\\\''/g")")
set +e
{ timeout --foreground -k 2 "$WAIT" script -qfec \
  "stty cols 1000 rows 50 2>/dev/null; exec $QC setup-token" /dev/null
  echo $? >"$RCF"; } | tee "$RAW" | python3 -Iu -c '
import re, sys
CSI = re.compile(rb"\x1b\[[0-9;?]*([A-Za-z])")
OSC = re.compile(rb"\x1b\][^\x07\x1b]*(\x07|\x1b\\)")
TOK = re.compile(rb"sk-ant-[A-Za-z0-9_-]*")
seen, buf = set(), b""
def show(line):
    line = TOK.sub(b"[hidden]", line).strip()
    if b"https://" in line and line not in seen:
        seen.add(line)
        sys.stdout.buffer.write(line + b"\n\n")
        sys.stdout.flush()
while True:
    b = sys.stdin.buffer.read1(4096)
    if not b:
        break
    buf = OSC.sub(b"", buf + b)
    # cursor moves end a visual line; colors (m) are dropped
    buf = CSI.sub(lambda m: b"" if m.group(1) == b"m" else b"\n", buf)
    parts = re.split(rb"[\r\n]", buf)
    buf = parts.pop()
    for p in parts:
        show(p)
show(buf)
'
rc=$?
set -e
TOKEN=$(sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' "$RAW" |
  grep -o 'sk-ant-oat[A-Za-z0-9_-]*' | tail -n 1 || true)
rm -f "$RAW"
if [ -z "$TOKEN" ] && case $(cat "$RCF") in 124|137) true;; *) false;; esac; then
  echo >&2  # script(1) leaves no newline
  echo "No code pasted in $WAIT s; nothing saved." >&2
  exit 1
fi
if [ -z "$TOKEN" ]; then
  echo "No token received (setup-token exit $rc); nothing saved." >&2
  exit 1
fi
printf '%s\n' "$TOKEN" >"$F.new"
chmod 600 "$F.new"; mv -f "$F.new" "$F"
TOKEN=""
echo "Saved: $F (mode $(stat -c %a "$F"))"

P=$H/.bash_profile
# shellcheck disable=SC2016  # expands later, in the login shell
L='[ -r ~/.config/claude-setup/claude-oauth-token ] && export CLAUDE_CODE_OAUTH_TOKEN="$(cat ~/.config/claude-setup/claude-oauth-token)"  # claude-setup #262'
grep -qF '# claude-setup #262' "$P" 2>/dev/null ||
  printf '\n%s\n' "$L" >>"$P"
echo "Login line: in $P"

if [ "${LOGIN_CHECK:-1}" = 1 ]; then
  if CLAUDE_CODE_OAUTH_TOKEN=$(cat "$F") timeout 120 "$CLAUDE" -p \
      "Reply with the single word ok" >/dev/null 2>&1; then
    echo "Login check: ok"
  else
    rc=$?; echo "Login check: FAILED (claude -p exit $rc)"; exit 1
  fi
fi
