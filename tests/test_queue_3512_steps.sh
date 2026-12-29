#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings use the vars
# wiki/queue/3512.steps (#3512, part of #1296): every file install-console-runner.sh
# copies (read from its own `for f in` list) plus the installer has a gsu-file
# line with the repo sha256 (so a new copied file without a pin fails), the
# dry run comes before the real run, the real run has no arguments, no service
# is started, every command is allowlisted, approval-queue builds the plan
# and refuses a wrong sha.
set -u
export GIT_AUTHOR_NAME=test GIT_AUTHOR_EMAIL=test@example.invalid
export GIT_COMMITTER_NAME=test GIT_COMMITTER_EMAIL=test@example.invalid
D=$(cd "$(dirname "$0")/.." && pwd)
S=${STEPS:-wiki/queue/3512.steps}
A=wiki/queue/allowlist.d/3512.txt
M=modules/console-runner
I=$M/install-console-runner.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fails=0
ok() { if eval "$2"; then echo "ok: $1"; else echo "FAIL: $1"; fails=$((fails+1)); fi; }
for x in board sec gh; do printf '#!/bin/sh\n' > "$T/$x"; chmod +x "$T/$x"; done
plan() {
  local R=$T/$1 f; mkdir -p "$R"
  for f in $S wiki/queue/allowlist.txt wiki/queue/allowlist.d/*.txt \
      $(awk '$1=="gsu-file"{print $2}' "$D/$S"); do
    mkdir -p "$R/$(dirname "$f")"; (cd "$D" && cp -p "$f" "$R/$f")
  done
  [ -n "${EDIT:-}" ] && (cd "$R" && eval "$EDIT")
  git init -q --bare "$T/$1.git"
  git -C "$R" init -q -b main && git -C "$R" remote add origin "$T/$1.git"
  git -C "$R" add -A && git -C "$R" commit -qm base
  git -C "$R" push -q origin HEAD:main && git -C "$R" fetch -q
  APPROVAL_QUEUE_TEST=1 PLANS_DIR=$T/$1.plans STATE_DIR=$T/$1.state \
    REPO_DIR=$R REF=origin/main BOARD_CMD=$T/board SECRETARY_CMD=$T/sec \
    GH=$T/gh REPO=OWNER/NAME "$D/tools/approval-queue" plan 3512 2>&1
}
out=$(plan good); rc=$?
ok "plan builds (rc $rc)" '[ $rc = 0 ]' || printf '%s\n' "$out" | tail -5
copied=$(awk '/^for f in console_runner.py/{g=1} g{print} g&&/; do$/{exit}' "$D/$I" | sed 's/^for f in //; s/; do$//' | sed 's|[\\]||g' | tr '\n' ' ')
ok "installer copy list found (got: $copied)" '[ -n "$copied" ]'
repo_copied=$(grep -o '\$REPO/[A-Za-z0-9_./-]*' "$D/$I" | sed 's|^\$REPO/||' | sort -u)
ok "installer \$REPO copy list found (got: $repo_copied)" '[ -n "$repo_copied" ]'
for f in $repo_copied; do
  ok "installer copies $f: the steps file pins it" 'grep -q "^gsu-file $f /opt/claude-setup/$f " "$D/$S"'
done
want_files="$I $M/start-console-session.sh tools/render-consent tools/check-console-provider wiki/legal/assisted-setup-consent.template.md $(cd "$D" && ls wiki/legal/consent-profiles/*.json) $(for c in $copied; do echo "$M/$c"; done) modules/browsing/live_session.py"
# the installer must still copy these three kinds from the repo (else this list is stale)
ok "installer still copies start-console-session.sh" 'grep -q "install -m 0755 .\$HERE/start-console-session.sh" "$D/$I"'
ok "installer still copies render-consent, template, profiles" 'grep -q "tools/render-consent" "$D/$I" && grep -q "assisted-setup-consent.template.md" "$D/$I" && grep -q "consent-profiles/\*.json" "$D/$I"'
for f in $want_files; do
  want=$(sha256sum "$D/$f" | cut -d' ' -f1)
  ok "$f pinned into /opt at its own hash" 'grep -qx "gsu-file $f /opt/claude-setup/$f $want" "$D/$S"'
done
ok "no other gsu-file lines" '[ "$(grep -c "^gsu-file " "$D/$S")" = "$(echo $want_files | wc -w)" ]'
cmds=$(grep -v '^#' "$D/$S" | grep -v '^gsu-file ' | grep .)
ok "dry run first, then the bare run" '[ "$cmds" = "/opt/claude-setup/$I --dry-run
/opt/claude-setup/$I" ]'
ok "nothing is enabled or started" '! grep -v "^#" "$D/$S" | grep -v "^gsu-file " | grep -Eq "enable|start|systemctl|podman"'
while read -r c; do
  ok "command allowlisted: $c" 'grep -qxF "${c%% *}" "$D/$A"'
done <<< "$cmds"
ok "dry run passes (CR_ROOT temp dir)" 'CR_ROOT=$(mktemp -d -p "$T") sh "$D/$I" --dry-run >/dev/null'
o=$(EDIT='sed -i "0,/ [0-9a-f]\{64\}$/s// 0000000000000000000000000000000000000000000000000000000000000000/" $S' plan badsha); rc=$?
ok "plan fails with a wrong pinned sha (rc $rc)" '[ $rc != 0 ]'
[ "$fails" = 0 ] && echo "PASS" || echo "FAIL: $fails"
exit $((fails > 0))
