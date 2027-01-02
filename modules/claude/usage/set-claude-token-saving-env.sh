#!/bin/sh
# set-claude-token-saving-env.sh: sets env settings in Claude Code's
# settings.json that cut tokens per reply (#72; decision record
# wiki/decisions/ - see README). Backs up settings.json first.
# Refuses to change a key that holds a different value unless
# FORCE=1. Safe to re-run.
#   CLAUDE_CODE_AUTO_COMPACT_WINDOW=120000: compact at 120k tokens
#   (default ~200k). Trial 12-08..12-10: 158-196k -> 59-65k per reply.
# The Stop hook firm restart ask follows this window (60%, decision 0362).
# Env: CLAUDE_SETTINGS (path), FORCE, COMPACT_WINDOW (default 120000).
set -eu
SET=${CLAUDE_SETTINGS:-$HOME/.claude/settings.json}
mkdir -p "$(dirname "$SET")"
[ -f "$SET" ] || echo '{}' > "$SET"
cp "$SET" "$SET.bak-token-env"
python3 -I - "$SET" "${FORCE:-0}" \
  "CLAUDE_CODE_AUTO_COMPACT_WINDOW=${COMPACT_WINDOW:-120000}" <<'PY'
import json, sys
path, force, pairs = sys.argv[1], sys.argv[2], sys.argv[3:]
d = json.load(open(path))
env = d.setdefault("env", {})
bad = 0
for p in pairs:
    k, v = p.split("=", 1)
    if env.get(k) == v:
        print(f"{k}: already {v}")
    elif k in env and force != "1":
        print(f"{k}: is {env[k]}, not {v}; FORCE=1 replaces it", file=sys.stderr)
        bad = 1
    else:
        env[k] = v
        print(f"{k}: set to {v}")
if not bad:
    open(path, "w").write(json.dumps(d, indent=2) + "\n")
sys.exit(bad)
PY
