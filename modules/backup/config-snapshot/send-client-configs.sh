#!/bin/sh
# send-client-configs.sh: copy config files from the device you connect
# FROM (e.g. iSH on a phone) to the server, where the nightly snapshot
# commits them to your private repo's client/ folder (after a secrets
# scan). Plain POSIX sh: runs in iSH (Alpine ash), macOS, Linux.
#
#   sh send-client-configs.sh HOST [FILE...]
#
# HOST: your SSH alias or USER@SERVER. FILE: paths under your home
# folder; default: .profile. Add more any time: sh ... HOST .profile .vimrc
# Never sends private keys (anything under .ssh/ except config, or any
# file whose name contains "id_").
# Env: DEST (folder in your server home, default client-configs;
# share it read-only with the Claude login, see README).
# Exit: 0 all sent, 1 a file failed, 2 usage.
set -u
[ $# -ge 1 ] || { echo "usage: sh send-client-configs.sh HOST [FILE...]" >&2; exit 2; }
H=$1; shift
[ $# -gt 0 ] || set -- .profile
DEST=${DEST:-client-configs}
rc=0
for f in "$@"; do
  f=${f#"$HOME"/}; f=${f#./}
  case "$f" in
    .ssh/config) ;;
    .ssh/*|*id_*) echo "skip $f: private keys are never sent"; continue ;;
    /*|*../*) echo "skip $f: give a path inside your home folder"; continue ;;
    *[\'\"\`\$\ \;\&\|]*) echo "skip $f: unusual characters in the name"; continue ;;
  esac
  [ -f "$HOME/$f" ] || { echo "skip $f: not found"; continue; }
  # one ssh login per file: mkdir + write. $DEST and $f expand here on
  # purpose (names with shell characters were rejected above).
  # shellcheck disable=SC2029
  if ssh "$H" "mkdir -p \"$DEST/\$(dirname '$f')\" && cat > \"$DEST/$f\"" < "$HOME/$f"; then
    echo "sent $f"
  else
    echo "FAILED $f"; rc=1
  fi
done
exit $rc
