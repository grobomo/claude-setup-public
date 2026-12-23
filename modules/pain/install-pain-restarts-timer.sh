#!/bin/bash
# install-pain-restarts-timer.sh (#2170): install the pain-restarts
# user timer of the main user (reads restart requests the responder
# writes, #2156). No root. Idempotent: an unchanged unit is not
# copied again. Refuses a symlinked unit dir or unit file, so a
# planted link cannot redirect the copy (#1737).
# Reports (does not fail on) missing /run dirs of decision 0186.
# Env for tests: SYSTEMCTL (default systemctl), HOME, PAIN_INPUTS_DIR,
# PAIN_OUTBOX_DIR (default /run/pain-inputs[/outbox]).
set -eu
here=$(dirname "$(readlink -f "$0")")
sc=${SYSTEMCTL:-systemctl}
d=$HOME/.config/systemd/user
for p in "$HOME/.config" "$HOME/.config/systemd" "$d"; do
  if [ -L "$p" ]; then echo "refused: $p is a symlink" >&2; exit 1; fi
done
mkdir -p "$d"
changed=0
for u in pain-restarts.service pain-restarts.timer; do
  t=$d/$u
  if [ -L "$t" ]; then echo "refused: $t is a symlink" >&2; exit 1; fi
  if [ -f "$t" ] && cmp -s "$here/$u.draft" "$t"; then
    echo "unchanged: $t"; continue
  fi
  install -m 0644 "$here/$u.draft" "$t.tmp"
  mv -f "$t.tmp" "$t"
  echo "installed: $t"; changed=1
done
if [ "$changed" = 1 ]; then "$sc" --user daemon-reload; fi
for pd in "${PAIN_INPUTS_DIR:-/run/pain-inputs}" "${PAIN_OUTBOX_DIR:-/run/pain-inputs/outbox}"; do
  if [ -d "$pd" ]; then echo "dir ok: $pd"
  else echo "missing dir: $pd (needs root: see wiki/decisions/0186-pain-inputs-dir.md)" >&2; fi
done
"$sc" --user enable --now pain-restarts.timer
