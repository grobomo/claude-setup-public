#!/bin/bash
# Tests for tools/spike-claude-p-memory-scope (#2736) with stub claudes,
# and pins the howto's recorded result to the script's output.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
H=${HOWTO:-$D/wiki/howto/claude-p-memory-scope-spike.md}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
S=$T/claude
# Logged-in stub: run 1 stores the prompt word in the settings dir (or a
# default dir); run 2 prints that dir's files.
cat >"$S" <<'EOS'
#!/bin/bash
M=$(printf '%s' "$*" | sed -n 's/.*autoMemoryDirectory":"\([^"]*\)".*/\1/p')
case "$*" in
 *Save*) printf '%s\n' "$*" >"$M/note.md";;
 *) cat "$M"/* 2>/dev/null || echo NONE;;
esac
EOS
chmod +x "$S"
O=$(CLAUDE=$S "$D/tools/spike-claude-p-memory-scope")
t "shared dir: run 2 sees run 1" 'grep -q "^env-only: run2-sees-run1=yes memory-files=1" <<<"$O"'
t "own dirs: run 2 does not" 'grep -q "^settings-key: run2-sees-run1=no memory-files=1" <<<"$O"'
printf '#!/bin/bash\necho "Not logged in"; exit 1\n' >"$S"
O=$(CLAUDE=$S "$D/tools/spike-claude-p-memory-scope")
t "not logged in is unverified" 'grep -q "^settings-key: run2-sees-run1=unverified-not-logged-in" <<<"$O"'
# The howto must state exactly the outcome recorded on 2026-12-24
# (worker account, not logged in). Update both when someone reruns it
# on a logged-in account.
t "howto exists" 'test -f "$H"'
for line in \
 "env-only: run2-sees-run1=unverified-not-logged-in memory-files=0" \
 "settings-key: run2-sees-run1=unverified-not-logged-in memory-files=0"; do
  t "howto states: ${line%% *}" 'grep -qxF "$line" "$H"'
done
t "howto says unproven" 'grep -q "^## Unproven" "$H"'
exit $fail
