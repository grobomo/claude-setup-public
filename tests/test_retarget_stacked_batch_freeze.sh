#!/bin/bash
# #1707: retarget-stacked-prs leaves PRs in a live batch token.
# shellcheck disable=SC2015
set -u
T=$(cd "$(dirname "$0")/.." && pwd)/tools/retarget-stacked-prs
D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
mkdir -p "$D/bin" "$D/s/merge-batch"
SHA=$(printf 'a%.0s' $(seq 40))
cat >"$D/bin/gh" <<G
#!/bin/bash
echo "\$*" >>"$D/calls"
case "\$*" in
 "pr list "*"--state open"*) cat "$D/open.json" ;;
 "pr list "*"--head claude2/510-base"*)
   echo '[{"number":10,"state":"MERGED","headRefOid":"$SHA"}]' ;;
 "api "*"commits/main"*) echo $SHA ;;
 "pr edit "*) ;;
 *) exit 1 ;;
esac
G
chmod +x "$D/bin/gh"
printf '{"base":"%s","prs":[{"n":20}]}' "$SHA" \
  >"$D/s/merge-batch/aabbccddeeff.json"
printf '#!/bin/sh\nexit 1\n' >"$D/bad.py"
run() { : >"$D/calls"
  echo '[{"number":'"$1"',"headRefName":"claude3/'"$1"'0-top","baseRefName":"claude2/510-base","headRefOid":"'"$SHA"'"}]' >"$D/open.json"
  PATH=$D/bin:$PATH REPO=o/r STATE_DIR=$D/s CLONE=$D/none \
    ROUTE_DB=$D/none.db "$T" 2>&1; }
f=0
ok() { echo "ok: $1"; }
bad() { echo "FAIL: $1"; f=1; }
o=$(run 20); grep -q "frozen, skipped" <<<"$o" &&
  ! grep -q "pr edit" "$D/calls" && ok held || bad "held: $o"
o=$(run 21); grep -q "pr edit 21 " "$D/calls" && ok free || bad "free: $o"
o=$(BATCH_TOKENS_PY=$D/bad.py run 21); grep -q "frozen, skipped" <<<"$o" &&
  ! grep -q "pr edit" "$D/calls" && ok unreadable || bad "unread: $o"
exit $f
