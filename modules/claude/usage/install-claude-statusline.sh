#!/bin/sh
# deploy-rerun: no
# (owns no unit; it edits Claude settings.json and fails on a different status line)
# install-claude-statusline.sh: sets Claude Code's status line to
# show-claude-statusline.py (model, 5-hour %, weekly %; logs the
# limits for wiki/usage.md). Backs up settings.json first. Refuses to
# replace a different status line unless FORCE=1. Safe to re-run.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SET=${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}
[ -f "$SET" ] || echo '{}' > "$SET"
cp "$SET" "$SET.bak-statusline"
python3 -I - "$SET" "python3 -I \"$HERE/show-claude-statusline.py\"" "${FORCE:-0}" <<'PY'
import json, sys
path, cmd, force = sys.argv[1:4]
d = json.load(open(path))
want = {"type": "command", "command": cmd}
have = d.get("statusLine")
if have == want:
    print("status line: already set"); sys.exit(0)
if have and force != "1":
    print("status line: a different one is set; FORCE=1 replaces it", file=sys.stderr); sys.exit(1)
d["statusLine"] = want
open(path, "w").write(json.dumps(d, indent=2) + "\n")
print("status line: set")
PY
