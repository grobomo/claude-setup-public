#!/bin/sh
# install-pain-chain-seal.sh: root chattr seal of the pain chain
# (#3240, R4a/R4b/R4c of wiki/plans/pain-chain-rotation.md).
# Not run by CI; a later gsu card applies it.
#
# Usage: sh install-pain-chain-seal.sh [--dry-run] [--root] [DIR]
#  DIR defaults to /var/lib/pain-scorer. Segments are the files
#  chain-NNNN.log in DIR; the highest number is the active one.
#  chattr +a on DIR and on the active segment (append only);
#  chattr +i on every full segment (one that has a successor).
#  Never renames. Safe to re-run (chattr is idempotent).
#  --dry-run: change nothing, print the exact chattr commands.
#  Without --root, a non-root run is refused (--root is for tests
#  with a fake chattr in PATH).
set -eu
DRY=0; OKROOT=0; D=/var/lib/pain-scorer; SEEN=0
for a in "$@"; do
  case $a in
    --dry-run) DRY=1 ;;
    --root) OKROOT=1 ;;
    -*) echo "Usage: $0 [--dry-run] [--root] [DIR]" >&2; exit 2 ;;
    *) [ "$SEEN" = 0 ] || { echo "Usage: $0 [--dry-run] [--root] [DIR]" >&2; exit 2; }
       D=$a; SEEN=1 ;;
  esac
done
if [ "$(id -u)" != 0 ] && [ "$OKROOT" != 1 ]; then
  echo "Refused: run as root (or pass --root for a test)." >&2; exit 1
fi
if [ ! -d "$D" ] || [ -L "$D" ]; then echo "no real directory $D" >&2; exit 1; fi
# Segments in name order (4 digits, so name order = number order).
SEGS=
for f in "$D"/chain-[0-9][0-9][0-9][0-9].log; do
  [ -e "$f" ] || continue
  if [ ! -f "$f" ] || [ -L "$f" ]; then echo "refused: $f is not a plain file" >&2; exit 1; fi
  SEGS="$SEGS $f"
done
run() {
  echo "chattr $1 $2"
  if [ "$DRY" = 0 ]; then chattr "$1" "$2"; fi
}
run +a "$D"
LAST=
for f in $SEGS; do
  [ -z "$LAST" ] || run +i "$LAST"
  LAST=$f
done
[ -z "$LAST" ] || run +a "$LAST"
if [ "$DRY" = 1 ]; then echo "dry run: nothing changed"; else echo "Done: chain sealed"; fi
