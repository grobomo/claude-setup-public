#!/bin/bash
# Render the runner unit drafts for this account and print the
# sudo plan to install them (#3290, decision 0229). Never runs
# sudo or root itself: the manager runs the printed commands.
# Usage: install-runner-units.sh [OUT_DIR]
#   OUT_DIR  where the rendered units go (default: a new mktemp dir)
# Env: RUNNER_DRAFT_DIR overrides the draft dir (tests).
# Exit: 0 rendered and plan printed; 1 draft missing or lacks
# KillMode=process (wait for #3289); 2 bad use.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
drafts=${RUNNER_DRAFT_DIR:-$here}
[ $# -le 1 ] || { echo "usage: $0 [OUT_DIR]" >&2; exit 2; }
user=$(id -un)
case $user in
  *[!a-z0-9_-]*|'') echo "refuse: odd account name" >&2; exit 2 ;;
esac
svc=$drafts/runner.service.draft
tmr=$drafts/runner.timer.draft
for f in "$svc" "$tmr"; do
  [ -f "$f" ] || { echo "refuse: missing $f" >&2; exit 1; }
done
if ! grep -qx 'KillMode=process' "$svc"; then
  echo "refuse: $svc lacks KillMode=process (wait for #3289)" >&2
  exit 1
fi
if [ $# -eq 0 ]; then
  out=$(mktemp -d) # keeps-tmp: the printed sudo cp reads it later
else
  out=$1
  # Root safety: this dir's files become system units via sudo.
  case $out in
    *[!A-Za-z0-9/._-]*|'') echo "refuse: OUT_DIR has odd characters" >&2; exit 2 ;;
  esac
  [ ! -L "$out" ] || { echo "refuse: OUT_DIR is a symlink" >&2; exit 2; }
  if [ -e "$out" ]; then
    [ -d "$out" ] || { echo "refuse: OUT_DIR not a dir" >&2; exit 2; }
    [ "$(stat -c %u "$out")" = "$(id -u)" ] \
      || { echo "refuse: OUT_DIR not owned by $user" >&2; exit 2; }
    case $(stat -c %A "$out") in
      ?????w????|????????w?) echo "refuse: OUT_DIR group/world writable" >&2; exit 2 ;;
    esac
  fi
  mkdir -p "$out"
fi
# USER as a whole word only: not inside other words.
sed "s/\bUSER\b/$user/g" "$svc" > "$out/runner.service"
sed "s/\bUSER\b/$user/g" "$tmr" > "$out/runner.timer"
if grep -qw USER "$out/runner.service" "$out/runner.timer"; then
  echo "refuse: USER left after render" >&2; exit 1
fi
echo "Rendered for $user into $out"
echo "Sudo plan (manager runs these; why: install system units):"
echo "sudo cp $out/runner.service $out/runner.timer /etc/systemd/system/"
echo "sudo systemctl daemon-reload"
echo "sudo systemctl enable --now runner.timer"
echo "Check: systemctl show runner.service -p KillMode"
echo "  (expect KillMode=process)"
echo "Check: systemctl is-active runner.timer (expect active)"
