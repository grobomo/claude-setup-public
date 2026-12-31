#!/bin/bash
# Fail when a user-facing label or prompt line in serve-comms-app.py uses
# "Claude" as a role (#3988). Code, model and product names are fine,
# and so is the app name "Claude todo", but only in the <title> (#4520, #4594).
# Lines listed in tests/claude-role-allowlist.txt are expected failures.
# Only prompt strings, titles, buttons and messages are checked: lines
# that are comments or code identifiers are skipped.
D=${NO_ROLE_DIR:-$(cd "$(dirname "$0")/.." && pwd)}
APP=$D/modules/comms-app/serve-comms-app.py
AL=$D/tests/claude-role-allowlist.txt
bad=0
while IFS= read -r line; do
  t=${line#"${line%%[![:space:]]*}"}
  grep -qxF -- "$t" <(grep -v '^#' "$AL") && continue
  echo "FAIL: Claude used as a role: $t"; bad=1
done < <(grep -P '^\s*"[^"]*Claude(?! (Code|Opus|Sonnet|Haiku|API|\d))|<(button|h[1-3]|label)[^>]*>[^<]*Claude(?! (Code|Opus|Sonnet|Haiku|API|\d))|<title>[^<]*Claude(?! (Code|Opus|Sonnet|Haiku|API|todo|\d))|textContent="[^"]*Claude(?! (Code|Opus|Sonnet|Haiku|API|\d))' "$APP")
[ $bad = 0 ] && echo "ok: no new Claude role in the app text"
exit $bad
