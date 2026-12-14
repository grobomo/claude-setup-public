#!/bin/sh
# install-totp-approve.sh v1 (#249 part 2)
# Root install of the TOTP approval tools. Run ONLY from a gsu plan
# after the user's yes (plan: wiki/plans/totp-approval.md, part 2):
#   $ gsu-run-private sh $GSU_FILES/inst $GSU_FILES/tv $GSU_FILES/ap
# (inst, tv, ap = this file, totp-verify.py, approve.py, each pinned
# with "$ gsu-file NAME SHA256 PATH").
#
#   install-totp-approve.sh VERIFIER APPROVE   install (or update)
#   install-totp-approve.sh undo               remove all three dirs
#
# Creates (all root-owned):
#   /usr/local/libexec/claude-approve/  755  totp-verify.py, approve.py
#   /etc/claude-approve/                700  secret (600)
#   /var/lib/claude-approve/            700  state, requests, records
# The secret is made only if none exists, and printed only then (one
# time: the user types it into the Authenticator app). A re-run never
# prints or replaces it. To rotate: undo, then install again.
# Env (tests only): ROOT=DIR installs under DIR and allows non-root.
set -eu
R=${ROOT:-}
LIB=$R/usr/local/libexec/claude-approve
ETC=$R/etc/claude-approve
VAR=$R/var/lib/claude-approve
fail() { echo "install-totp-approve: $*" >&2; exit 1; }
if [ "$(id -u)" = 0 ]; then OWN="-o root -g root"
elif [ -n "$R" ]; then OWN=""
else fail "run as root (from a gsu plan)"; fi
# Refuse symlinks: root must not follow a planted link out of place.
for d in "$LIB" "$ETC" "$VAR"; do
  [ ! -L "$d" ] || fail "$d is a symlink"
done

if [ "${1:-}" = undo ]; then
  rm -rf "$LIB" "$ETC" "$VAR"
  echo "removed: $LIB $ETC $VAR"; exit 0
fi
[ $# = 2 ] || fail "usage: VERIFIER APPROVE | undo"
{ [ -f "$1" ] && [ -f "$2" ]; } || fail "source file missing"
umask 077  # nothing below is ever readable by others, even briefly
# shellcheck disable=SC2086  # OWN is empty or two words on purpose
install -d -m 755 $OWN "$LIB"
# shellcheck disable=SC2086
install -m 755 $OWN "$1" "$LIB/totp-verify.py"
# shellcheck disable=SC2086
install -m 755 $OWN "$2" "$LIB/approve.py"
# shellcheck disable=SC2086
install -d -m 700 $OWN "$ETC" "$VAR"
PY=$(command -v python3) || fail "python3 not found"
if [ -e "$ETC/secret" ]; then
  echo "kept existing secret (not shown again)"
else
  out=$("$PY" -I "$LIB/totp-verify.py" new-secret)
  sec=$(printf '%s\n' "$out" | sed -n 1p)
  printf '%s\n' "$sec" > "$ETC/secret.tmp"
  chmod 600 "$ETC/secret.tmp"
  mv "$ETC/secret.tmp" "$ETC/secret"
  echo "NEW SECRET (shown once; add it to the Authenticator app,"
  echo "'Enter a setup key', time based):"
  printf '%s\n' "$out"
fi
echo "installed: $LIB (verifier, approve), $ETC, $VAR"
