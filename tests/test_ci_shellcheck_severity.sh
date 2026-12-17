#!/bin/bash
# #1155: CI and local shellcheck use the same severity (warning).
# 1) tools/shellcheck-ci passes an info-only file, fails a warning.
# 2) Workflows: some step must call tools/shellcheck-ci and no step may
#    call bare `shellcheck` (except --version). No SKIP (#1190).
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

# Bare calls: a run step whose command starts with shellcheck, also
# after && or ; or in a "run: |" block line (except --version).
chk() { # DIR: print bare calls, one per line
  grep -nE -- '(run:|&&|;|^[[:space:]]+-?[[:space:]]*)[[:space:]]*shellcheck([[:space:]]|$)' \
    "$1"/*.yml 2>/dev/null | grep -vE 'shellcheck[[:space:]]+--version'
}
bare=$(chk "$WF")
if ! grep -qF 'tools/shellcheck-ci' "$WF"/*.yml 2>/dev/null; then
  echo "FAIL no workflow step uses tools/shellcheck-ci"; bad=1
elif [ -n "$bare" ]; then
  echo "FAIL bare shellcheck in a workflow; use tools/shellcheck-ci:"
  printf '%s\n' "$bare"; bad=1
else echo "ok: every workflow shellcheck step uses tools/shellcheck-ci"; fi

# The check itself: a fixture with a bare step must be caught.
mkdir "$t/wf"
printf 'steps:\n  - run: tools/shellcheck-ci a.sh\n  - run: shellcheck b.sh\n' > "$t/wf/x.yml"
if [ -n "$(chk "$t/wf")" ]; then echo "ok: bare step in fixture caught"
else echo "FAIL bare step in fixture not caught"; bad=1; fi
printf 'steps:\n  - run: tools/shellcheck-ci a.sh\n  - run: shellcheck --version\n' > "$t/wf/x.yml"
if [ -z "$(chk "$t/wf")" ]; then echo "ok: --version allowed"
else echo "FAIL --version flagged"; bad=1; fi
exit $bad
