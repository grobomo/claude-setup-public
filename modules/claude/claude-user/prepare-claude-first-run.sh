#!/bin/sh
# prepare-claude-first-run.sh: pre-answer Claude Code's first-run
# screens for an account, so its owner only has to log in (#107).
#
#   sudo sh prepare-claude-first-run.sh [--bypass] USER
#   (or as USER itself)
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
# --bypass (opt-in): also sets ~/.claude/settings.json
#   permissions.defaultMode = bypassPermissions and
#   skipDangerousModePermissionPrompt = true (backup first:
#   settings.json.bak). Claude then runs tools without asking;
#   only for an account with no sudo rights (#107, plan 70).
# Also sets git user.name = USER and user.email =
# USER@users.noreply.example (global), only when unset (#425).
# Also sets cleanupPeriodDays (7) via set-transcript-retention.sh (#4150).
# The login itself (OAuth in a browser) stays with the user.
# Runs the write as USER (file stays theirs, mode 600).
# Exit: 0 ok, 1 failed, 2 usage.
set -eu
B=""
[ "${1:-}" = --bypass ] && { B=1; shift; }
U=${1:-}
[ -n "$U" ] || { echo "usage: $0 [--bypass] USER" >&2; exit 2; }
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
print("prepare-claude-first-run: wrote " + p)
if sys.argv[3]:
    import shutil
    p = os.path.join(home, ".claude", "settings.json")
    os.makedirs(os.path.dirname(p), mode=0o700, exist_ok=True)
    d = {}
    if os.path.exists(p):
        shutil.copy2(p, p + ".bak")
        with open(p) as f:
            d = json.load(f)
    d.setdefault("permissions", {})["defaultMode"] = "bypassPermissions"
    d["skipDangerousModePermissionPrompt"] = True
    with open(p + ".tmp", "w") as f:
        json.dump(d, f, indent=2)
    os.replace(p + ".tmp", p)
    print("prepare-claude-first-run: bypass mode in " + p)
os.umask(old)
'
# Run a command as USER: asuser CMD ARG... (#425)
asuser() {
    if [ "$(id -un)" = "$U" ]; then
        "$@"
    elif [ "$(id -u)" = 0 ] && command -v runuser >/dev/null; then
        runuser -u "$U" -- "$@"
    elif [ "$(id -u)" = 0 ] && command -v su >/dev/null; then
        # shellcheck disable=SC2016  # "$@" expands in the inner sh
        su -s /bin/sh "$U" -c 'exec "$@"' sh "$@"
    elif [ "$(id -u)" = 0 ]; then
        echo "runuser/su not found: install util-linux" >&2; exit 2
    else
        echo "run as root or as $U" >&2; exit 2
    fi
}
asuser python3 -c "$PY" "$H" "$V" "$B"
asuser sh "$(dirname "$0")/set-transcript-retention.sh" "$H" || true
# Git identity, so the account can commit (#425). Only when unset:
# an identity the owner chose is kept.
if command -v git >/dev/null; then
    for K in name email; do
        [ -n "$(asuser git config --global "user.$K" 2>/dev/null)" ] && continue
        case $K in
            name) X=$U ;;
            *) X=$U@users.noreply.example ;;
        esac
        asuser git config --global "user.$K" "$X"
    done
    echo "prepare-claude-first-run: git identity set (if it was unset)"
else
    echo "prepare-claude-first-run: git not installed, identity skipped"
fi
echo "Next ($U): run claude, then /login and open the link."
