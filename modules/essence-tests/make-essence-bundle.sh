#!/bin/bash
# make-essence-bundle.sh OUT_DIR
# Copy Claude's "essence" (global rules, project memory, settings with
# hooks, skills, private wiki) into OUT_DIR for a second Claude, then
# scan it for secrets. Any finding: OUT_DIR is deleted, exit 1.
# Never copied: transcripts, ~/.ssh, gh auth, tokens, the private
# repo root (hidden ME answers), this module (the checks).
# Plan: wiki/plans/essence-transfer-tests.md (step 3).
# Env: REPO (default: repo of this script), PRIVATE_WIKI (default
#   ~/claude-setup-private/wiki).
# Exit: 0 ok, 1 secret found, 2 usage / OUT_DIR exists.
set -u
OUT=${1:-}
[ -n "$OUT" ] || { echo "usage: $0 OUT_DIR"; exit 2; }
[ -e "$OUT" ] && { echo "$OUT exists: pick a new folder"; exit 2; }
REPO=${REPO:-$(cd "$(dirname "$0")/../.." && pwd)}
PW=${PRIVATE_WIKI:-$HOME/claude-setup-private/wiki}
C=$HOME/.claude
MEM=$C/projects/$(echo "$REPO" | tr / -)/memory

mkdir -p "$OUT/claude" || exit 2
cp_if() { [ -e "$1" ] && cp -R "$1" "$2"; }
cp_if "$C/CLAUDE.md" "$OUT/claude/"
cp_if "$C/settings.json" "$OUT/claude/"
cp_if "$C/skills" "$OUT/claude/"
cp_if "$MEM" "$OUT/memory"
cp_if "$PW" "$OUT/private-wiki"

# Secret scan: token and key shapes (values are never printed).
RX='gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}'
RX="$RX|sk-ant-[A-Za-z0-9_-]{20,}|BEGIN [A-Z ]*PRIVATE KEY"
RX="$RX|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}"
hits=$(grep -rlE "$RX" "$OUT")
if [ -n "$hits" ]; then
  echo "SECRET-LIKE TEXT, bundle removed. Files:"
  echo "$hits" | sed "s|^$OUT/||"
  rm -rf "$OUT"
  exit 1
fi
echo "bundle: $OUT"
(cd "$OUT" && find . -type f | sed 's|^\./||' | sort)
