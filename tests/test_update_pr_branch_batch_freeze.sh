#!/bin/bash
# #1705: update-pr-branch-if-stale leaves PRs in a live batch token.
# shellcheck disable=SC2015
set -u
T=$(cd "$(dirname "$0")/.." && pwd)/tools/update-pr-branch-if-stale
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/bin" "$D/s/merge-batch"
SHA=$(printf 'a%.0s' $(seq 40))
cat >"$D/bin/gh" <<G
#!/bin/bash
echo "\$*" >>"$D/calls"
case "\$*" in
 "pr view"*) echo "main $SHA" ;;
 *"compare/"*) echo 3 ;;
 *"check-runs"*) printf '0\n5\n' ;;
 *"commits/main"*) echo $SHA ;;
 "pr update-branch"*) ;;
esac
G
chmod +x "$D/bin/gh"
echo "PUBLIC_REPO=o/r" >"$D/board.env"
printf '{"base":"%s","prs":[{"n":7}]}' "$SHA" \
  >"$D/s/merge-batch/aabbccddeeff.json"
printf '#!/bin/sh\nexit 1\n' >"$D/bad.py"
run() { : >"$D/calls"
  PATH=$D/bin:$PATH BOARD_CONFIG=$D/board.env STATE_DIR=$D/s \
    "$T" "$@" 2>&1; }
f=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; f=1; }
o=$(run 7); grep -q "live batch token" <<<"$o" &&
  ! grep -q update-branch "$D/calls" && ok held || bad "held: $o"
o=$(run 8); grep -q "^updated" <<<"$o" &&
  grep -q "update-branch 8" "$D/calls" && ok free || bad "free: $o"
o=$(BATCH_TOKENS_PY=$D/bad.py run 8); grep -q "token read failed" <<<"$o" &&
  ! grep -q update-branch "$D/calls" && ok unreadable || bad "unread: $o"
exit $f
