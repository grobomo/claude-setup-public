# shellcheck shell=bash
# #4927: a Queued card whose text names a P0 PR that waits over 4 h is boosted to P1.
# Sourced by test_route_cards_to_workers.sh (uses its reset, cards, card, r, chk, W).
cat >"$T/bin/readcard" <<'XEOF'
#!/bin/bash
[ "$1" = 6 ] && echo "Done when: PRs 4022 and 4073 are unblocked" || echo "plain card"
XEOF
chmod +x "$T/bin/readcard"; export ROUTE_CARDBODY_CMD=$T/bin/readcard
oldpr=$(( $(date +%s) - 6*3600 )); newpr=$(( $(date +%s) - 3600 ))
mkpr() { printf '[{"number":4073,"title":"#20 x","files":[],"headRefName":"claude3/20-x","created":%s}]' "$1"; }
export ROUTE_PR_FILES_CMD="cat $T/prfiles.json"
reset; cards "$(card 20 Now 0 "$W")" "$(card 5 Queued 2 "$W")" "$(card 6 Queued 3 "$W")"
mkpr "$oldpr" >"$T/prfiles.json"; r
chk "BP1 card naming a P0 PR waiting 6 h outranks a prio-2 card" '[[ $OUT == *"claude2: gets #6"* && $OUT == *"#6 boosted to P1"* ]]'
reset; cards "$(card 20 Now 0 "$W")" "$(card 5 Queued 2 "$W")" "$(card 6 Queued 3 "$W")"
mkpr "$newpr" >"$T/prfiles.json"; r
chk "BP2 the PR waits only 1 h: no boost" '[[ $OUT == *"claude2: gets #5"* && $OUT != *boosted* ]]'
reset; cards "$(card 20 Now 3 "$W")" "$(card 5 Queued 2 "$W")" "$(card 6 Queued 3 "$W")"
mkpr "$oldpr" >"$T/prfiles.json"; r
chk "BP3 the PR is not a P0 card's: no boost" '[[ $OUT == *"claude2: gets #5"* ]]'
export ROUTE_PR_FILES_CMD="echo []"
