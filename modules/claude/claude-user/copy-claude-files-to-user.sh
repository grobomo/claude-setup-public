#!/bin/sh
# copy-claude-files-to-user.sh v1
# Copies Claude's working files from the admin's home into Claude's
# own account (plan wiki/plans/claude-user-migration.md, step 2), then
# fixes the home path in config files, symlinks and Claude Code's
# project folders (named after the path: memory lives there).
# The admin's copies are NOT touched (rollback source).
#
# Usage (as root):  sh copy-claude-files-to-user.sh ADMIN [NAME] [--refresh]
#   ADMIN      the admin account the files come from
#   NAME       Claude's account (create-claude-user.sh), default: claude
#   --refresh  copy again although NAME has the files already (only
#              before the switch: it overwrites NAME's versions)
# Exit: 0 ok, 1 a check failed, 2 usage/unsupported.
set -eu
REFRESH=no; ARGS=""
for a in "$@"; do
  case $a in --refresh) REFRESH=yes ;; *) ARGS="$ARGS $a" ;; esac
done
# shellcheck disable=SC2086
set -- $ARGS
ADMIN=${1:-}; NAME=${2:-claude}
LINE="======================================"
box() { echo; echo "$LINE"; for t in "$@"; do echo " $t"; done; echo "$LINE"; }
fail() { box "PROBLEM:" "$@"; exit 1; }
[ -n "$ADMIN" ] || { box "Usage (as root):" "sh copy-claude-files-to-user.sh" "  ADMIN [NAME] [--refresh]"; exit 2; }
[ "$(id -u)" = 0 ] || { box "Needs root."; exit 2; }
id "$ADMIN" >/dev/null 2>&1 || fail "No such account: $ADMIN"
id "$NAME" >/dev/null 2>&1 || fail "No account $NAME:" "run create-claude-user.sh first"
AH=$(getent passwd "$ADMIN" | cut -d: -f6)
NH=$(getent passwd "$NAME" | cut -d: -f6)
for h in "$AH" "$NH"; do
  case $h in /*[!A-Za-z0-9/_.-]*|""|/) fail "Odd home path: $h" ;; esac
done

# What moves (relative to the home). Missing ones are skipped.
ITEMS="claude-setup claude-setup-private .local/state/claude-setup
.claude .config/claude-setup .config/gh .config/systemd/user
.local/bin/gh .local/bin/claude-native .local/share/claude
.ssh/id_ed25519_vps2 .ssh/id_ed25519_vps2.pub"
# Config files where the admin's home path is rewritten.
FIX=".config/claude-setup .config/systemd/user .claude/settings.json
.claude/CLAUDE.md"

if [ -e "$NH/claude-setup" ] && [ $REFRESH = no ]; then
  fail "$NH/claude-setup exists already." "Again before the switch: add --refresh"
fi

n=0
for i in $ITEMS; do
  [ -e "$AH/$i" ] || [ -L "$AH/$i" ] || { echo "skip (not there): ~/$i"; continue; }
  mkdir -p "$NH/$(dirname "$i")"
  if [ -d "$AH/$i" ] && [ ! -L "$AH/$i" ]; then
    mkdir -p "$NH/$i"; cp -a "$AH/$i/." "$NH/$i/"
  else
    cp -a "$AH/$i" "$NH/$i"
  fi
  n=$((n+1)); echo "copied ~/$i"
done

# ssh: only the vps2 block of the admin's config (not the admin's own hosts).
if [ -f "$AH/.ssh/config" ] && grep -q '^Host vps2$' "$AH/.ssh/config"; then
  touch "$NH/.ssh/config"
  if ! grep -q '^Host vps2$' "$NH/.ssh/config"; then
    awk '/^Host /{p=($0=="Host vps2")} p' "$AH/.ssh/config" >> "$NH/.ssh/config"
  fi
  echo "ssh config: Host vps2 block"
  # known_hosts: only vps2's host keys (hashed lines too), so the
  # first ssh as the new user does not ask to trust the host.
  if [ -f "$AH/.ssh/known_hosts" ] && command -v ssh-keygen >/dev/null; then
    kh=$(ssh -G -F "$AH/.ssh/config" vps2 2>/dev/null |
      awk '$1=="hostname"{h=$2} $1=="port"{p=$2}
        END{if(h!="") print (p==""||p==22) ? h : "["h"]:"p}')
    touch "$NH/.ssh/known_hosts"
    if [ -n "$kh" ] && ! ssh-keygen -F "$kh" -f "$NH/.ssh/known_hosts" | grep -q .; then
      ssh-keygen -F "$kh" -f "$AH/.ssh/known_hosts" | grep -v '^#' >> "$NH/.ssh/known_hosts" || true
    fi
    echo "known_hosts: vps2 entries ($(grep -c . "$NH/.ssh/known_hosts") line(s))"
  else
    echo "skip: known_hosts (none, or no ssh-keygen)"
  fi
fi

# Home path: /ADMIN-HOME followed by / or quote or space or end of line.
AE=$(printf '%s' "$AH" | sed 's/[.]/\\./g')
for f in $FIX; do
  [ -e "$NH/$f" ] || continue
  find "$NH/$f" -type f -exec sed -i -E "s#$AE([/\"' ]|\$)#$NH\\1#g" {} +
done
# Symlinks that point into the admin's home (e.g. claude-native, *.wants).
find "$NH" -type l | while read -r l; do
  t=$(readlink "$l")
  case $t in "$AH"/*) ln -sfn "$NH${t#"$AH"}" "$l"; echo "relinked ${l#"$NH"/}" ;; esac
done
# Claude Code project folders: path with / and . as - (memory is inside).
AK=$(printf '%s' "$AH" | tr '/.' '--'); NK=$(printf '%s' "$NH" | tr '/.' '--')
if [ -d "$NH/.claude/projects" ]; then
  for d in "$NH/.claude/projects/$AK" "$NH/.claude/projects/$AK"-*; do
    [ -d "$d" ] || continue
    b=$(basename "$d"); nb="$NK${b#"$AK"}"
    if [ -e "$NH/.claude/projects/$nb" ]; then
      cp -a "$d/." "$NH/.claude/projects/$nb/"; rm -rf "$d"
    else
      mv "$d" "$NH/.claude/projects/$nb"
    fi
    echo "project folder $b -> $nb"
  done
fi
# Default dotfiles for Claude's account (user's template, 2026-12-09):
# templates/home/X -> ~/.X, only when missing (never overwrite edits).
TPL=$(cd "$(dirname "$0")" && pwd)/templates/home
for t in tmux.conf bashrc.d/new.sh; do
  [ -e "$NH/.$t" ] && { echo "template kept (exists): ~/.$t"; continue; }
  mkdir -p "$NH/$(dirname ".$t")"; cp "$TPL/$t" "$NH/.$t"
  echo "template: ~/.$t"
done
grep -q 'bashrc\.d' "$NH/.bashrc" 2>/dev/null ||
  echo "NOTE: ~/.bashrc does not read ~/.bashrc.d (add a loop)"
chown -R "$NAME:$NAME" "$NH"
chmod 700 "$NH"
[ -d "$NH/.ssh" ] && chmod 700 "$NH/.ssh" && chmod 600 "$NH/.ssh/config" 2>/dev/null
[ -f "$NH/.ssh/id_ed25519_vps2" ] && chmod 600 "$NH/.ssh/id_ed25519_vps2"
[ -f "$NH/.ssh/known_hosts" ] && chmod 600 "$NH/.ssh/known_hosts"

# Checks.
left=""
for f in $FIX; do
  [ -e "$NH/$f" ] || continue
  h=$(grep -rlE "$AE([/\"' ]|\$)" "$NH/$f" 2>/dev/null || true)
  left="$left$h"
done
[ -z "$left" ] || fail "Admin home path still in:" "$left"
bad=$(find "$NH" ! -user "$NAME" -print -quit)
[ -z "$bad" ] || fail "Not owned by $NAME: $bad"
bl=$(find "$NH" -type l -lname "$AH/*" -print -quit)
[ -z "$bl" ] || fail "Symlink into admin home: $bl"
[ -e "$NH/.claude/projects/$AK" ] && fail "Old project folder left: $AK"
box "OK: $n items copied to $NAME." "Admin copies untouched (rollback)." \
    "Next: plan step 3 checks as $NAME."
