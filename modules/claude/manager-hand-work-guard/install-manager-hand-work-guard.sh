#!/bin/sh
# install-manager-hand-work-guard.sh (#4380): adds the hand-work guard
# to the MANAGER's settings.json (PreToolUse).  Also adds the nudge hook (#4683). Never run it for a worker
# account or the auto reviewer. Backs up settings.json; safe to re-run.
# deploy-rerun: run
# Env: CLAUDE_SETTINGS (default ~/.claude/settings.json).
# "remove" as first argument takes the hook out again.
set -eu
H=$(cd "$(dirname "$0")" && pwd)
SET=${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}
[ -f "$SET" ] || echo '{}' > "$SET"
cp "$SET" "$SET.bak-manager-hand-work-guard"
python3 -I - "$SET" "$H" "${1:-install}" <<'PY'
import json, sys
path, here, cmd = sys.argv[1:4]
with open(path, encoding="utf-8") as f:
    s = json.load(f)
groups = s.setdefault("hooks", {}).setdefault("PreToolUse", [])
for g in groups:
    g["hooks"] = [h for h in g.get("hooks", [])
                  if "/manager-hand-work-guard/" not in h.get("command", "")]
groups[:] = [g for g in groups if g.get("hooks")]
if cmd != "remove":
    groups.append({"matcher": "Bash|Edit|Write|NotebookEdit", "hooks": [
        {"type": "command",
         "command": f'python3 -I "{here}/deny-manager-hand-work.py"'}]})
    groups.append({"matcher": "Bash", "hooks": [
        {"type": "command",
         "command": f'python3 -I "{here}/deny-chore-hand-work.py"'}]})
    groups.append({"matcher": "Bash", "hooks": [
        {"type": "command",
         "command": f'python3 -I "{here}/nudge-manager-hand-work.py"'}]})
with open(path, "w", encoding="utf-8") as f:
    json.dump(s, f, indent=2)
    f.write("\n")
print(cmd + ": done")
PY
