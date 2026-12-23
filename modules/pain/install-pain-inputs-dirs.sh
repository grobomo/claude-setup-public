#!/bin/bash
# install-pain-inputs-dirs.sh USER (#2331, decision 0187): create the
# pain-inputs group (sysusers.d) and the /run/pain-inputs dirs
# (tmpfiles.d) of decision 0186, owned by USER (the main user).
# Runs as root via gsu (wiki/queue/2309.steps). Idempotent: a conf
# file whose content is unchanged is not rewritten. Refuses a symlink
# at each conf file, its folder and each dir. Makes a missing conf
# folder (0755). Exits non-zero unless
# both dirs show USER:pain-inputs 2750.
# Test hooks (ignored as root): SYSUSERS_D, TMPFILES_D, GETENT,
# SYSTEMD_SYSUSERS, SYSTEMD_TMPFILES, STAT, PAIN_INPUTS_DIR.
set -eu
umask 022
die() { echo "refused: $*" >&2; exit 1; }
[ $# = 1 ] || die "usage: $0 USER"
u=$1
case $u in ''|-*|*[!a-z0-9_-]*) die "bad user name: $u" ;; esac
if [ "$(id -u)" = 0 ]; then
  unset SYSUSERS_D TMPFILES_D GETENT SYSTEMD_SYSUSERS
  unset SYSTEMD_TMPFILES STAT PAIN_INPUTS_DIR
fi
sd=${SYSUSERS_D:-/etc/sysusers.d}
td=${TMPFILES_D:-/etc/tmpfiles.d}
ge=${GETENT:-getent}
su_bin=${SYSTEMD_SYSUSERS:-systemd-sysusers}
tf_bin=${SYSTEMD_TMPFILES:-systemd-tmpfiles}
st=${STAT:-stat}
base=${PAIN_INPUTS_DIR:-/run/pain-inputs}
"$ge" passwd "$u" >/dev/null || die "no such user: $u"
# put_conf FILE CONTENT: write only when the content differs.
put_conf() {
  [ -L "$(dirname "$1")" ] && die "$(dirname "$1") is a symlink"
  [ -L "$1" ] && die "$1 is a symlink"
  if [ -f "$1" ] && [ "$(cat "$1")" = "$2" ]; then
    echo "unchanged: $1"; return 0
  fi
  printf '%s\n' "$2" > "$1.tmp"
  chmod 0644 "$1.tmp"
  mv -f "$1.tmp" "$1"
  echo "written: $1"
}
sf=$sd/pain-inputs.conf
tf=$td/pain-inputs.conf
for p in "$base" "$base/outbox"; do
  [ -L "$p" ] && die "$p is a symlink"
done
# A fresh host may lack /etc/sysusers.d (#2482: the responder
# restart-looped, status 216). Make a missing conf dir; a symlink
# there is still refused.
for d in "$sd" "$td"; do
  [ -L "$d" ] && die "$d is a symlink"
  [ -d "$d" ] || install -d -m 0755 "$d"
done
put_conf "$sf" "g pain-inputs -"
"$su_bin" "$sf"
put_conf "$tf" "d /run/pain-inputs 2750 $u pain-inputs -
d /run/pain-inputs/outbox 2750 $u pain-inputs -"
"$tf_bin" --create "$tf"
rc=0
for p in "$base" "$base/outbox"; do
  [ -L "$p" ] && die "$p is a symlink"
  got=$("$st" -c '%U:%G %a' "$p" 2>/dev/null) || got=missing
  echo "$p $got"
  [ "$got" = "$u:pain-inputs 2750" ] || { echo "FAIL: $p wants $u:pain-inputs 2750" >&2; rc=1; }
done
exit $rc
