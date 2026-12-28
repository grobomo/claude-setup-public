#!/usr/bin/env bash
# #3782: merged PRs come from NOTE_REPO, else
# PUBLIC_REPO, else board.env; never REPO.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
T=${DRAFT_NOTE_TOOL:-$here/tools/draft-weekly-process-note}
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
fail=0
# chk NAME CMD...: ok if CMD succeeds
chk() {
  n=$1; shift
  if "$@"; then echo "ok: $n"
  else echo "FAIL: $n"; fail=1; fi
}
# shellcheck disable=SC2317 # called via chk
got() { [ "$(cat "$d/log")" = "$1" ]; }
cat > "$d/fake" <<'F'
#!/bin/sh
for a; do last=$a; done
echo "$last" > "$FAKE_LOG"
exit 1
F
chmod +x "$d/fake"
run() {
  : > "$d/log"
  env -i PATH="$PATH" HOME="$d" \
    STATE_DIR="$d/st" USAGE_CSV="$d/none" \
    BOARD_CONFIG="$d/none.env" \
    NOTE_PRS_CMD="$d/fake" FAKE_LOG="$d/log" \
    NOW=1800000000 "$@" python3 -I "$T" \
    > "$d/out" 2>&1
}
run REPO=board PUBLIC_REPO=code
chk "PUBLIC_REPO beats REPO" got code
chk "no-data line names repo" grep -q \
  "no data: merged PRs from code" "$d/out"
run REPO=board PUBLIC_REPO=code NOTE_REPO=x
chk "NOTE_REPO first" got x
echo 'PUBLIC_REPO=fromenv' > "$d/b.env"
run REPO=board BOARD_CONFIG="$d/b.env"
chk "board.env last" got fromenv
chk "docstring order" grep -q \
  'NOTE_REPO, then PUBLIC_REPO, then public_repo()' "$T"
exit $fail
