#!/bin/sh
# install-clock-jobs-env.sh (#2842, part of #1728)
# Writes /etc/clock/jobs.env (root, 0600) from the manager's private
# values file, so no host name or account path is in the repo.
# Installed by the approval queue as
# /usr/local/sbin/claude-install-clock-jobs-env (wiki/queue/2842.steps).
#
#   claude-install-clock-jobs-env        (no arguments)
#
# Source: ~/.config/clock/jobs.env.values of PLANUSER (from
# /etc/claude-sudo-window.conf), owned by it, mode 0600, no symlink.
# Read as that account (runuser), so root never follows its links.
# Keys: HUB_DB VPS_HOST SHIP_SSH_KEY THIRD_WATCHER_URL_FILE
# PUSH_SUBS_FILE SHIP_HOST_KEY (the VPS key: "TYPE BASE64", needs
# VPS_HOST). With SHIP_HOST_KEY it writes /etc/clock/ship_known_hosts
# (root, 0644, "VPS_HOST TYPE BASE64"; never into jobs.env) and adds
# SHIP_KNOWN_HOSTS=that path to jobs.env, so ship-backup pins the host
# key (#2949). Any other key (DEADMAN_SUBS_SEND_CMD: run as root
# by send-push-subs) refuses the whole file. Prints key names and the
# sha256, never a value.
# Tests: run NOT as root with CLOCK_ENV_TEST=1, CLOCK_ENV_VALUES and
# CLOCK_ENV_TARGET (known_hosts goes next to it). As root PATH is fixed and no variable is read.
set -eu
fail() { echo "install-clock-jobs-env: $*" >&2; exit 1; }
[ $# = 0 ] || fail "usage: no arguments"
if [ "$(id -u)" = 0 ]; then
  PATH=/usr/sbin:/usr/bin:/sbin:/bin
  CONF=/etc/claude-sudo-window.conf
  PU=$(sed -n 's/^PLANUSER=//p' "$CONF" 2>/dev/null | head -n 1)
  printf '%s\n' "$PU" | grep -qxE '[a-z_][a-z0-9_-]{0,31}' \
    || fail "no PLANUSER in $CONF"
  ent=$(getent passwd "$PU") || fail "no such user: $PU"
  H=$(printf '%s\n' "$ent" | cut -d: -f6)
  SRC=$H/.config/clock/jobs.env.values
  UID_OK=$(id -u "$PU")
  T=/etc/clock/jobs.env
  readsrc() { runuser -u "$PU" -- cat "$SRC"; }
else
  [ "${CLOCK_ENV_TEST:-}" = 1 ] || fail "run as root (from a gsu plan)"
  SRC=${CLOCK_ENV_VALUES:?} T=${CLOCK_ENV_TARGET:?}
  UID_OK=$(id -u)
  readsrc() { cat "$SRC"; }
fi
export LC_ALL=C
D=$(dirname "$T")

[ ! -L "$SRC" ] || fail "values file is a symlink"
[ -f "$SRC" ] || fail "no values file: $SRC"
[ "$(stat -c %u "$SRC")" = "$UID_OK" ] || fail "values file not owned by its account"
[ "$(stat -c %a "$SRC")" = 600 ] || fail "values file mode is not 0600"

tmp=$(mktemp) || fail "mktemp"
trap 'rm -f "$tmp"' EXIT
readsrc > "$tmp" || fail "cannot read values file"

keys=''
n=0
while IFS= read -r line || [ -n "$line" ]; do
  n=$((n + 1))
  case $line in ''|'#'*) continue ;; esac
  k=${line%%=*}
  [ "$k" != "$line" ] || fail "line $n: not KEY=VALUE"
  v=${line#*=}
  case $k in
    VPS_HOST) re='[A-Za-z0-9][A-Za-z0-9.-]*' ;;
    SHIP_HOST_KEY)
      re='(ssh-ed25519|ecdsa-sha2-nistp(256|384|521)|ssh-rsa) [A-Za-z0-9+/]+=*' ;;
    HUB_DB|SHIP_SSH_KEY|THIRD_WATCHER_URL_FILE|PUSH_SUBS_FILE)
      re='/[A-Za-z0-9._/-]*' ;;
    *) fail "line $n: key not allowed: $(printf '%s' "$k" | tr -cd 'A-Z0-9_' | cut -c1-40)" ;;
  esac
  printf '%s\n' "$v" | grep -qxE "$re" || fail "line $n: bad value for $k"
  case " $keys " in *" $k "*) fail "line $n: $k twice" ;; esac
  keys="$keys${keys:+ }$k"
done < "$tmp"
[ -n "$keys" ] || fail "values file has no keys"
HK=$(sed -n 's/^SHIP_HOST_KEY=//p' "$tmp")
if [ -n "$HK" ]; then
  VH=$(sed -n 's/^VPS_HOST=//p' "$tmp")
  [ -n "$VH" ] || fail "SHIP_HOST_KEY needs VPS_HOST"
fi

[ ! -L "$D" ] || fail "$D is a symlink"
[ ! -L "$T" ] || fail "$T is a symlink"
[ -d "$D" ] || mkdir -m 0755 "$D" || fail "cannot make $D"
new=$(mktemp "$D/.jobs.env.XXXXXX") || fail "mktemp in $D"
trap 'rm -f "$tmp" "$new"' EXIT
chmod 0600 "$new"
# jobs.env = the values minus SHIP_HOST_KEY, plus SHIP_KNOWN_HOSTS
if [ -n "$HK" ]; then
  KH=$D/ship_known_hosts
  [ ! -L "$KH" ] || fail "$KH is a symlink"
  khn=$(mktemp "$D/.ship_known_hosts.XXXXXX") || fail "mktemp in $D"
  trap 'rm -f "$tmp" "$new" "$khn"' EXIT
  chmod 0644 "$khn"
  printf '%s %s\n' "$VH" "$HK" > "$khn"
  mv -f "$khn" "$KH"
  { grep -v '^SHIP_HOST_KEY=' "$tmp"; echo "SHIP_KNOWN_HOSTS=$KH"; } > "$new"
else
  cat "$tmp" > "$new"
fi
s1=$(sha256sum < "$new" | cut -d' ' -f1)
mv -f "$new" "$T"
s2=$(sha256sum < "$T" | cut -d' ' -f1)
[ "$s1" = "$s2" ] || fail "written file differs from the source"
echo "keys: $keys"
echo "sha256: $s2"
echo "Done: $T ($(stat -c '%U %a' "$T"))"
