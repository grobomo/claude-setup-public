#!/bin/bash
# install-cloud-leaf-cert.sh: install a cloud leaf cert and its key
# into the cert dir (#1359, plan wiki/plans/cloud-credentials.md 0.5).
#   install-cloud-leaf-cert.sh CERT KEY [DEST_DIR]
# DEST_DIR default /etc/cloud-cert; it must exist with mode 700 (the
# helper setup makes it). Refuses (exit 1, nothing copied) when:
#   - CERT or KEY is a symlink or not a regular file
#   - KEY is group or world readable (any 077 bit set)
#   - CERT, KEY or DEST_DIR sits inside a git work tree
#   - KEY does not match CERT, or CERT is already expired
#   - DEST_DIR is missing, a symlink, or not mode 700
# Prints the subject and expiry; never prints the key.
set -euo pipefail
die() { echo "REFUSED: $*" >&2; exit 1; }
[ $# -ge 2 ] && [ $# -le 3 ] || {
  echo "usage: $0 CERT KEY [DEST_DIR]" >&2; exit 2; }
cert=$1 key=$2 dest=${3:-/etc/cloud-cert}

in_git_tree() { # walk up from the dir; a .git file or dir = work tree
  local d
  d=$(cd "$(dirname "$1")" && pwd -P)
  while :; do
    [ -e "$d/.git" ] && return 0
    [ "$d" = / ] && return 1
    d=$(dirname "$d")
  done
}

for f in "$cert" "$key"; do
  [ -L "$f" ] && die "$f is a symlink"
  [ -f "$f" ] || die "$f is not a regular file"
  in_git_tree "$f" && die "$f is inside a git work tree"
done
mode=$(stat -c %a "$key")
(( (8#$mode & 8#077) == 0 )) || die "$key mode $mode: group/world can read it (chmod 600)"
[ -L "$dest" ] && die "$dest is a symlink"
[ -d "$dest" ] || die "$dest missing (run the helper setup first)"
[ "$(stat -c %a "$dest")" = 700 ] || die "$dest must be mode 700"
in_git_tree "$dest/x" && die "$dest is inside a git work tree"

cpub=$(openssl x509 -in "$cert" -noout -pubkey 2>/dev/null) \
  || die "$cert is not a PEM certificate"
kpub=$(openssl pkey -in "$key" -pubout 2>/dev/null) \
  || die "$key is not a readable private key"
[ "$cpub" = "$kpub" ] || die "key does not match the cert"
openssl x509 -in "$cert" -noout -checkend 0 >/dev/null \
  || die "cert already expired"

umask 077
install -m 600 "$cert" "$dest/leaf.crt.new"
install -m 600 "$key" "$dest/leaf.key.new"
mv -f "$dest/leaf.key.new" "$dest/leaf.key"
mv -f "$dest/leaf.crt.new" "$dest/leaf.crt"
openssl x509 -in "$dest/leaf.crt" -noout -subject -enddate
echo "installed: $dest/leaf.crt and leaf.key (mode 600)"
