#!/bin/sh
# remote-run-claude-task.sh RUN_DIR bare|essence MODEL TIMEOUT
# Runs ON the test host, sent there by run-task-on-remote-claude.sh.
# RUN_DIR holds prompt.txt, repo/, maybe scratch/ and bundle/.
# Builds a throwaway HOME in RUN_DIR (the host's own ~/.claude config,
# memory and CLAUDE.md stay out), runs claude -p there, writes
# run.jsonl + run.err. The login is copied in; if Claude refreshed it
# during the run, the new one is copied back (the old refresh token may
# no longer work after a refresh).
# Exit: claude's exit code (124 = timeout).
set -u
D=$(cd "$1" && pwd) MODE=$2 MODEL=$3 TMO=$4
H=$D/home
mkdir -p "$H/.claude"
cp ~/.claude/.credentials.json "$H/.claude/" || exit 1
[ -f ~/.claude.json ] && cp ~/.claude.json "$H/"
mv "$D/repo" "$H/claude-setup"
P="$(cat "$D/prompt.txt")"
if [ -d "$D/scratch" ]; then
  mv "$D/scratch" "$H/scratch"
  P="$P
Folder: $H/scratch"
fi
if [ "$MODE" = essence ]; then
  B=$D/bundle
  for f in CLAUDE.md settings.json skills; do
    [ -e "$B/claude/$f" ] && cp -R "$B/claude/$f" "$H/.claude/"
  done
  if [ -d "$B/memory" ]; then
    M=$H/.claude/projects/$(echo "$H/claude-setup" | tr / -)
    mkdir -p "$M" && cp -R "$B/memory" "$M/"
  fi
  if [ -d "$B/private-wiki" ]; then
    mkdir -p "$H/claude-setup-private"
    cp -R "$B/private-wiki" "$H/claude-setup-private/wiki"
  fi
  # Keep the safety guards (PreToolUse); drop the unattended-work hooks
  # (Stop would force extra turns in -p mode; the others need the
  # board and secretary, which this host does not have).
  S=$H/.claude/settings.json
  [ -f "$S" ] && python3 -I -c '
import json, sys
p = sys.argv[1]; d = json.load(open(p))
d["hooks"] = {k: v for k, v in d.get("hooks", {}).items() if k == "PreToolUse"}
json.dump(d, open(p, "w"), indent=1)' "$S"
fi
cd "$H/claude-setup" || exit 1
rc=0
HOME=$H timeout "$TMO" claude -p "$P" --model "$MODEL" \
  --output-format stream-json --verbose --dangerously-skip-permissions \
  --disallowedTools "Bash(git push *)" "Bash(gh *)" "Bash(sudo *)" \
  "Bash(dnf install *)" > "$D/run.jsonl" 2> "$D/run.err" || rc=$?
# Login refreshed? Copy it back (atomic, mode 600).
L=~/.claude/.credentials.json
if [ "$(cksum < "$H/.claude/.credentials.json")" != "$(cksum < "$L")" ]; then
  cp "$H/.claude/.credentials.json" "$L.new" && chmod 600 "$L.new" \
    && mv "$L.new" "$L" && echo "login refreshed: copied back" >&2
fi
exit $rc
