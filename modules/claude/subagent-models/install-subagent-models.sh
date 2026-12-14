#!/bin/sh
# install-subagent-models.sh: for the account running it (#246):
#  - copies scan-files.md (Haiku, read-only) to ~/.claude/agents/
#  - sets env CLAUDE_CODE_SUBAGENT_MODEL=sonnet in settings.json
# Backs up settings.json; refuses to change a different existing
# value unless FORCE=1; safe to re-run.
# Env: CLAUDE_DIR (default ~/.claude), FORCE, SUBAGENT_MODEL.
set -eu
H=$(cd "$(dirname "$0")" && pwd)
C=${CLAUDE_DIR:-$HOME/.claude}
mkdir -p "$C/agents"
cp "$H/scan-files.md" "$C/agents/scan-files.md"
echo "agent: $C/agents/scan-files.md"
SET=$C/settings.json
[ -f "$SET" ] || echo '{}' > "$SET"
cp "$SET" "$SET.bak-subagent-model"
python3 -I - "$SET" "${FORCE:-0}" "${SUBAGENT_MODEL:-sonnet}" <<'PY'
import json, sys
path, force, val = sys.argv[1:4]
k = "CLAUDE_CODE_SUBAGENT_MODEL"
d = json.load(open(path))
env = d.setdefault("env", {})
if env.get(k) == val:
    print(f"{k}: already {val}")
elif k in env and force != "1":
    print(f"{k}: is {env[k]}, not {val}; FORCE=1 replaces it", file=sys.stderr)
    sys.exit(1)
else:
    env[k] = val
    print(f"{k}: set to {val}")
    open(path, "w").write(json.dumps(d, indent=2) + "\n")
PY
