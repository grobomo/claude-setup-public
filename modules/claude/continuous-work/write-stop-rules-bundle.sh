#!/bin/sh
# write-stop-rules-bundle.sh v1
# Writes every stop-rules/*.yaml (skipping names that start with _) into
# one file, STATE_DIR/stop-rules.txt, for the Stop judge.
# Why: the judge (an agent hook) can Read a fixed path but cannot list a
# folder or expand *.yaml; before this it silently read no rules
# (found 2026-12-06 with a canary test). Atomic rename: the judge never
# sees a half-written file. Run by show-session-facts.sh and the installer.
# Env: STATE_DIR (default ~/.local/state/claude-setup), RULES_DIR.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
RULES=${RULES_DIR:-$HERE/stop-rules}
ST=${STATE_DIR:-$HOME/.local/state/claude-setup}
OUT=$ST/stop-rules.txt
mkdir -p "$ST"
tmp=$(mktemp "$ST/.stop-rules.XXXXXX")
n=0
for f in "$RULES"/*.yaml; do
  [ -f "$f" ] || continue
  case ${f##*/} in _*) continue ;; esac
  { printf -- '--- rule file: %s\n' "${f##*/}"; cat "$f"; echo; } >> "$tmp"
  n=$((n + 1))
done
printf -- '--- end: %s rule(s)\n' "$n" >> "$tmp"
chmod 0644 "$tmp"; mv -f "$tmp" "$OUT"
echo "$n"
