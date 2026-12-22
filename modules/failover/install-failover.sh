#!/bin/sh
# install-failover.sh: main host root part of failover (#2147, part
# of #1728; plan wiki/plans/rebuild-phase-8.md section 6, step 3).
#
# Usage (as root, a gsu-run plan line):
#   sh install-failover.sh [PUBKEY_FILE]   install
#   sh install-failover.sh --undo          remove
# Makes the system user claude-fence (home /var/lib/claude-fence) and
# a sudoers drop-in that lets it run ONLY the root-owned fence-self
# at /opt/claude-setup/modules/failover/fence-self. With PUBKEY_FILE
# (one public key line from the VPS: ssh-ed25519 or ecdsa-sha2-nistp256,
# no options) it writes the root-owned authorized_keys line
#   command="sudo -n FENCE_SELF",restrict KEY
# Without it no key is installed: nobody can log in yet. Re-runs are
# safe; a re-run with a new key replaces the old key line.
# Undo: this script with --undo (sudoers, key, user, home).
# Env (tests): ROOT (prefix for all paths; account commands are then
# logged to ROOT/accounts.log, not run), VISUDO.
set -eu
U=claude-fence
FS=/opt/claude-setup/modules/failover/fence-self
UNDO=0; KEYF=
case ${1:-} in
  --undo) [ $# = 1 ] || { echo "Usage: $0 [PUBKEY_FILE|--undo]" >&2; exit 2; }; UNDO=1;;
  -*) echo "Usage: $0 [PUBKEY_FILE|--undo]" >&2; exit 2;;
  *) [ $# -le 1 ] || { echo "Usage: $0 [PUBKEY_FILE|--undo]" >&2; exit 2; }; KEYF=${1:-};;
esac
if [ "$(id -u)" = 0 ]; then
  # gsu runs steps with env -i; never let test hooks redirect a root
  # run (#1737).
  [ -z "${ROOT:-}${VISUDO:-}" ] || { echo "ROOT/VISUDO refused as root" >&2; exit 1; }
else
  [ -n "${ROOT:-}" ] || { echo "Run as root." >&2; exit 1; }
fi
R=${ROOT:-}
VS=${VISUDO:-visudo}
H=$R/var/lib/$U
SD=$R/etc/sudoers.d/$U
AK=$H/.ssh/authorized_keys
acct() {  # account changes: logged in tests, run as root
  if [ -n "$R" ]; then echo "$*" >> "$R/accounts.log"; else "$@"; fi
}
nolink() {
  for p in "$@"; do
    [ ! -L "$p" ] || { echo "Refused: $p is a symlink" >&2; exit 1; }
  done
}
nolink "$H" "$H/.ssh" "$AK" "$AK.tmp" "$SD" "$SD.tmp"
if [ $UNDO = 1 ]; then
  rm -f "$SD" "$AK" "$AK.tmp"
  rmdir "$H/.ssh" 2>/dev/null || true
  if [ -n "$R" ] || getent passwd "$U" >/dev/null; then acct userdel -r "$U" || true; fi
  rm -rf "$H"
  echo "Done: $U removed"
  exit 0
fi
[ -f "$R$FS" ] || { echo "Missing $FS (pin it with gsu-file first)" >&2; exit 1; }
key=
if [ -n "$KEYF" ]; then
  [ -f "$KEYF" ] || { echo "No such file: $KEYF" >&2; exit 1; }
  [ "$(wc -l < "$KEYF")" -le 1 ] || { echo "Key file: one line only" >&2; exit 1; }
  key=$(cat "$KEYF")
  case $key in
    "ssh-ed25519 "*|"ecdsa-sha2-nistp256 "*) ;;
    *) echo "Bad key: want ssh-ed25519 or ecdsa-sha2-nistp256, no options" >&2; exit 1;;
  esac
  printf '%s\n' "$key" | grep -Eq '^[a-z0-9-]+ [A-Za-z0-9+/=]+( [A-Za-z0-9._@-]+)?$' \
    || { echo "Bad key line" >&2; exit 1; }
fi
if [ -n "$R" ] || ! getent passwd "$U" >/dev/null; then
  acct useradd --system --user-group --home-dir "/var/lib/$U" --create-home --shell /bin/sh "$U"
fi
umask 022
mkdir -p "$H" "$R/etc/sudoers.d"
# Home and key stay root-owned: the user cannot edit its own key line.
acct chown root:root "$H"
chmod 0755 "$H"
t=$SD.tmp
printf '%s ALL=(root) NOPASSWD: %s\n' "$U" "$FS" > "$t"
chmod 0440 "$t"
if [ -z "$R" ] || command -v "$VS" >/dev/null 2>&1; then
  "$VS" -cf "$t" >/dev/null || { rm -f "$t"; echo "sudoers check failed" >&2; exit 1; }
fi
mv "$t" "$SD"
if [ -n "$key" ]; then
  mkdir -p "$H/.ssh"
  printf 'command="sudo -n %s",restrict %s\n' "$FS" "$key" > "$AK.tmp"
  chmod 0644 "$AK.tmp"
  mv "$AK.tmp" "$AK"
  chmod 0755 "$H/.ssh"
  acct chown -R root:root "$H/.ssh"
  echo "Done: $U, sudoers and key installed"
else
  echo "Done: $U and sudoers installed, no key yet (re-run with PUBKEY_FILE)"
fi
