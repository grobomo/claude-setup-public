#!/bin/sh
# login-github-with-token.sh: log the CURRENT user into GitHub CLI
# with a token typed hidden (never echoed, never on a command line,
# never in a file). Then sets git to use gh and shows the status.
# Run as the user who needs the login, e.g.:
#   sudo -iu claude2 login-github-with-token.sh
# Env (tests): GH (default gh).
set -eu
GH=${GH:-gh}
command -v "$GH" >/dev/null 2>&1 || { echo "gh not found" >&2; exit 2; }
if [ -t 0 ]; then
  printf 'Paste the token, then Enter (hidden): '
  stty -echo; trap 'stty echo' EXIT INT TERM
  IFS= read -r T || T=""
  stty echo; trap - EXIT INT TERM; echo
else
  IFS= read -r T || T=""
fi
[ -n "$T" ] || { echo "No token given; nothing changed." >&2; exit 1; }
printf '%s\n' "$T" | "$GH" auth login --with-token
T=""; unset T
"$GH" auth setup-git
"$GH" auth status
