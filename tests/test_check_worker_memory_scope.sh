#!/bin/bash
# Tests for tests/live/check-worker-memory-scope.sh (#2780) with fake claudes on PATH.
# shellcheck disable=SC2016,SC2034
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
X=$D/tests/live/check-worker-memory-scope.sh
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }
mkdir "$T/bin"
# fake claude that must never run in a dry run
printf '#!/bin/bash\ntouch %s/ran\n' "$T" >"$T/bin/claude"
chmod +x "$T/bin/claude"
O=$(PATH=$T/bin:$PATH bash "$X" --dry-run); rc=$?
t "dry run exits 0" '[ $rc = 0 ]'
t "dry run prints three cases" '[ "$(grep -c "claude -p" <<<"$O")" = 3 ]'
t "dry run: env-only has no settings key" 'grep "^env-only:" <<<"$O" | grep -qv -- --settings'
t "dry run: settings-key has the key" 'grep "^settings-key:" <<<"$O" | grep -q autoMemoryDirectory'
t "dry run does not call claude" '[ ! -e "$T/ran" ]'
# honest fake: reads only the dir named in --settings
cat >"$T/bin/claude" <<'EOS'
#!/bin/bash
M=$(printf '%s' "$*" | sed -n 's/.*autoMemoryDirectory":"\([^"]*\)".*/\1/p')
[ -n "$M" ] && cat "$M"/* 2>/dev/null || echo NONE
EOS
O=$(PATH=$T/bin:$PATH bash "$X"); rc=$?
t "scoped: exit 0" '[ $rc = 0 ]'
t "scoped: control sees" 'grep -q "^control: sees=yes files=1" <<<"$O"'
t "scoped: env-only default dir" 'grep -q "^env-only: sees=no (default" <<<"$O"'
t "scoped: key does not" 'grep -q "^settings-key: sees=no files=0" <<<"$O"'
# leaky fake: ignores the key, always reads the marker dir
cat >"$T/bin/claude" <<'EOS'
#!/bin/bash
cat "$(dirname "$PWD")"/shared/*
EOS
O=$(PATH=$T/bin:$PATH bash "$X"); rc=$?
t "leaky: exit 1" '[ $rc = 1 ]'
t "leaky: FAIL line" 'grep -q "^FAIL: settings-key" <<<"$O"'
# blind fake: NONE for every run (timeout, error): control misses, so no false pass
printf '#!/bin/bash\necho NONE\n' >"$T/bin/claude"
O=$(PATH=$T/bin:$PATH bash "$X"); rc=$?
t "blind control: exit 2" '[ $rc = 2 ]'
t "blind control: inconclusive, no ok" 'grep -q "^inconclusive:" <<<"$O" && ! grep -q "^ok:" <<<"$O"'
printf '#!/bin/bash\necho "Not logged in"; exit 1\n' >"$T/bin/claude"
O=$(PATH=$T/bin:$PATH bash "$X"); rc=$?
t "not logged in: skip, exit 0" '[ $rc = 0 ] && grep -q "^skip:" <<<"$O"'
exit $fail
