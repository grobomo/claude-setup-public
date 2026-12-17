#!/bin/bash
# #1155: CI and local shellcheck use the same severity (warning).
# 1) tools/shellcheck-ci passes an info-only file, fails a warning.
# 2) Workflows: once any step calls tools/shellcheck-ci, no step may
#    call bare `shellcheck` (except --version). Before the workflow
#    patch is applied (manager step), part 2 prints SKIP.
# Env: D=repo root, WF=workflow dir (for the fixture checks).
D=${D:-$(cd "$(dirname "$0")/.." && pwd)}
WF=${WF:-$D/.github/workflows}
bad=0
t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
# shellcheck disable=SC2016 # literal $1 on purpose
printf '#!/bin/bash\necho $1\n' > "$t/info.sh"
printf '#!/bin/bash\nx=1\n' > "$t/warn.sh"
if "$D/tools/shellcheck-ci" "$t/info.sh" >/dev/null; then
  echo "ok: info-only file passes"
else echo "FAIL info-only file fails"; bad=1; fi
if "$D/tools/shellcheck-ci" "$t/warn.sh" >/dev/null; then
  echo "FAIL warning file passes"; bad=1
else echo "ok: warning file fails"; fi

# Bare calls: a run step whose command starts with shellcheck.
bare=$(grep -nE -- '-[[:space:]]*run:[[:space:]]*shellcheck([[:space:]]|$)' \
  "$WF"/*.yml 2>/dev/null | grep -vE 'shellcheck[[:space:]]+--version')
if ! grep -qF 'tools/shellcheck-ci' "$WF"/*.yml 2>/dev/null; then
  echo "SKIP workflows: no step uses tools/shellcheck-ci yet (#1155)"
elif [ -n "$bare" ]; then
  echo "FAIL bare shellcheck in a workflow; use tools/shellcheck-ci:"
  printf '%s\n' "$bare"; bad=1
else echo "ok: every workflow shellcheck step uses tools/shellcheck-ci"; fi
exit $bad
