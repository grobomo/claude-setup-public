#!/bin/sh
# prepare-claude-first-run.sh: pre-answer Claude Code's first-run
# screens for an account, so its owner only has to log in (#107).
#
#   sudo sh prepare-claude-first-run.sh USER     (or as USER itself)
#
# Writes into USER's ~/.claude.json (merged; other keys are kept):
#   hasCompletedOnboarding  true   -> no welcome/theme screens
#   lastOnboardingVersion   the installed `claude --version`
#   projects[HOME].hasTrustDialogAccepted true -> no "trust this
#                                    folder?" prompt in the home dir
# These are the keys an onboarded account has on the reference
# server (checked 2026-12-10); they are not documented settings, so
# a Claude Code update may rename them (the script then still exits
# 0; the screens just show once).
# The login itself (OAuth in a browser) stays with the user.
# Runs the write as USER (file stays theirs, mode 600).
# Exit: 0 ok, 1 failed, 2 usage.
set -eu
U=${1:-}
[ -n "$U" ] || { echo "usage: $0 USER" >&2; exit 2; }
id "$U" >/dev/null 2>&1 || { echo "no such user: $U" >&2; exit 2; }
H=$(getent passwd "$U" | cut -d: -f6)
CLAUDE=${CLAUDE_BIN:-claude}
V=$("$CLAUDE" --version 2>/dev/null | awk '{print $1; exit}') || V=""

PY='
import json, os, sys
home, ver = sys.argv[1], sys.argv[2]
p = os.path.join(home, ".claude.json")
d = {}
if os.path.exists(p):
    with open(p) as f:
        d = json.load(f)
d["hasCompletedOnboarding"] = True
if ver:
    d["lastOnboardingVersion"] = ver
d.setdefault("projects", {}).setdefault(home, {})["hasTrustDialogAccepted"] = True
old = os.umask(0o077)
tmp = p + ".tmp"
with open(tmp, "w") as f:
    json.dump(d, f, indent=2)
os.replace(tmp, p)
os.umask(old)
print("prepare-claude-first-run: wrote " + p)
'
if [ "$(id -un)" = "$U" ]; then
    python3 -c "$PY" "$H" "$V"
elif [ "$(id -u)" = 0 ] && command -v runuser >/dev/null; then
    runuser -u "$U" -- python3 -c "$PY" "$H" "$V"
elif [ "$(id -u)" = 0 ] && command -v su >/dev/null; then
    # shellcheck disable=SC2016  # $0-$2 expand in the inner sh
    su -s /bin/sh "$U" -c 'python3 -c "$0" "$1" "$2"' "$PY" "$H" "$V"
elif [ "$(id -u)" = 0 ]; then
    echo "runuser/su not found: install util-linux" >&2; exit 2
else
    echo "run as root or as $U" >&2; exit 2
fi
echo "Next ($U): run claude, then /login and open the link."
