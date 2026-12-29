#!/bin/bash
# #2615, #4032 (part of #1728): a tools/local-tests.d conf whose command
# runs a *_readme*.sh test maps a module folder (trailing /), never a
# README.md path, so a change to any file in the folder runs the test. RP_CONF_DIR
# overrides the dir (mutation tests).
D=$(cd "$(dirname "$0")/.." && pwd)
C=${RP_CONF_DIR:-$D/tools/local-tests.d}
# Confs not yet moved to a folder prefix (#4032 follow-up cards; the card
# was only partly done, 7 exempt; follow-up #N: see PR 4034 body); a new
# conf must not be added here.
SKIP=" backup-readme-init-1728.conf every-readme-checked-1728.conf
 modules-readme-1728.conf readme-first-steps-1728.conf
 tools-readme-2394.conf vps-builder-sub-readmes-2460.conf
 wiki-readme-links-1492.conf "
fail=0
n=0
for f in "$C"/*.conf; do
  [ -f "$f" ] || continue
  case "$SKIP" in *[[:space:]]"$(basename "$f")"[[:space:]]*) continue ;; esac
  bad=$(grep -v '^#' "$f" | awk -F'\t' '$2 ~ /_readme[^ \/]*\.sh/ {print $1}' |
    grep -E '(^|/)README\.md$')
  grep -v '^#' "$f" | cut -f2 | grep -qE '_readme[^ /]*\.sh' || continue
  n=$((n + 1))
  if [ -n "$bad" ]; then
    echo "FAIL: $(basename "$f") maps README.md, use the folder: $bad"
    fail=1
  fi
done
[ "$n" -gt 0 ] || { echo "FAIL: no readme test conf found"; fail=1; }
[ $fail = 0 ] && echo "ok: $n readme test confs map folders"
# Mutation (#4034): the scan itself must catch a README.md path and pass a
# folder. Skipped when RP_CONF_DIR is set (that run is the inner one).
if [ -z "${RP_CONF_DIR:-}" ]; then
  T=$(mktemp -d)
  trap 'rm -rf "$T"' EXIT
  printf 'modules/x/README.md\tbash tests/test_x_readme.sh\n' >"$T/bad.conf"
  RP_CONF_DIR=$T bash "$0" >/dev/null 2>&1 &&
    { echo "FAIL: README.md mapping was not caught"; fail=1; }
  rm -f "$T/bad.conf"
  printf 'modules/x/\tbash tests/test_x_readme.sh\n' >"$T/good.conf"
  RP_CONF_DIR=$T bash "$0" >/dev/null 2>&1 ||
    { echo "FAIL: folder mapping was refused"; fail=1; }
  [ $fail = 0 ] && echo "ok: mutation caught, folder accepted"
fi
exit $fail
