#!/bin/sh
# install-hide-pr-attribution.sh: for the account running it (#538):
# sets attribution.pr to "" in settings.json, which hides the
# "Generated with Claude Code" line in pull requests. The commit
# trailer (attribution.commit) and all other keys stay as they are.
# Already set: file untouched, no backup. Otherwise backs up first.
# Env: CLAUDE_DIR (default ~/.claude).
# Docs: https://code.claude.com/docs/en/settings-reference.md#attribution
set -eu
C=${CLAUDE_DIR:-$HOME/.claude}
SET=$C/settings.json
mkdir -p "$C"
[ -f "$SET" ] || echo '{}' > "$SET"
python3 -I - "$SET" <<'PY'
import json, shutil, sys
path = sys.argv[1]
d = json.load(open(path))
a = d.get("attribution", {})
if not isinstance(a, dict):
    print("attribution is not an object; fix by hand", file=sys.stderr)
    sys.exit(1)
if a.get("pr") == "":
    print("attribution.pr: already empty")
    sys.exit(0)
shutil.copy(path, path + ".bak-hide-pr-attribution")
a["pr"] = ""
d["attribution"] = a
open(path, "w").write(json.dumps(d, indent=2) + "\n")
print("attribution.pr: set to empty")
PY
