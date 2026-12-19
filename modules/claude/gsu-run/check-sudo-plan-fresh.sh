#!/bin/sh
# check-sudo-plan-fresh.sh v1 (#1323)
# gsu refuses a plan whose text already ran (claude-sudo-window.sh
# v5: sha256 in the root-only used-plans). That refusal comes only
# after the user typed gsu: a lost round trip (#249). This checks
# the same thing BEFORE "run gsu" is announced, without root: it
# builds the text gsu hashes (sudo-plan.md + sudo-plans/*.md,
# joined the way gsu joins them, printable ASCII only) and compares
# its sha256 with every past window's plan.md (group-readable).
# Exit 0: fresh (or nothing staged / no log readable).
# Exit 1: already ran; prints the window id. Restage = new text.
# Env (tests): STATE_DIR, PLANS_DIR, ROOT_LOG, ACCOUNT.
set -u
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
ROOT_LOG=${ROOT_LOG:-/var/log/claude-sudo-window}
ACCOUNT=${ACCOUNT:-$(id -un)}
PLAN=$ST/sudo-plan.md
PLANS=${PLANS_DIR:-$ST/sudo-plans}
# Same join as claude-sudo-window.sh ("v7: plans stack").
combined() {
  [ -f "$PLAN" ] && cat "$PLAN"
  for f in "$PLANS"/*.md; do
    [ -f "$f" ] || continue
    printf "\n=== stacked plan: %s ===\n" "${f##*/}"; cat "$f"
  done
}
h=$(combined 2>/dev/null | tr -cd '\11\12\40-\176' | sha256sum | cut -d' ' -f1)
# gsu refuses an empty plan anyway: nothing to check.
[ -n "$(combined 2>/dev/null | tr -cd '\11\12\40-\176')" ] || exit 0
for p in "$ROOT_LOG"/*/plan.md; do
  [ -r "$p" ] || continue
  d=${p%/plan.md}
  # gsu v13: same text from another account is a different run;
  # a window with no account file blocks every account.
  a=$(cat "$d/account" 2>/dev/null || true)
  [ -z "$a" ] || [ "$a" = "$ACCOUNT" ] || continue
  [ "$(sha256sum "$p" | cut -d' ' -f1)" = "$h" ] || continue
  echo "check-sudo-plan-fresh: this plan already ran (window ${d##*/})."
  echo "Restage = new text: write a new plan before asking for gsu."
  exit 1
done
exit 0
