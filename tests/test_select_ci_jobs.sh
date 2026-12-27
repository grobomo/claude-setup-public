#!/bin/bash
# shellcheck disable=SC2016,SC2034  # checks are eval strings
# Tests for tools/select-ci-jobs (#256): which
# test-modules jobs a change needs. Fixture repo,
# plus a smoke test on the real workflow.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
SEL=$D/tools/select-ci-jobs
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
ok() { pass=$((pass + 1)); echo "ok   $1"; }
no() { fail=$((fail + 1)); echo "FAIL $1"; }
t() { if eval "$2"; then ok "$1"; else no "$1"; fi; }

# Fixture: a grouped module, a one-level module
# (own README), a test naming a helper tool.
mkdir -p "$T/modules/grp/mod1" "$T/modules/solo" \
  "$T/tests" "$T/tools" "$T/wf"
touch "$T/modules/solo/README.md"
echo 'tools/helper "$@"' >"$T/tests/test_a.sh"
cat >"$T/wf/w.yml" <<'Y'
on:
  push:
    paths: ["modules/**", "tests/test_a.sh", "tools/**"]
jobs:
  one:
    steps:
      - run: bash modules/grp/mod1/tests/t.sh
  solo:
    steps:
      - run: bash modules/solo/tests/t.sh
  a:
    steps:
      - run: bash tests/test_a.sh
permissions: {}
Y
# #3497: a job runs tools/helper2, which imports shared.
echo 'import shared' >"$T/tools/helper2"
echo 'X = 1' >"$T/tools/shared.py"
echo 'tools/helper2' >"$T/tests/test_b.sh"
sed -i 's|^permissions|  b:\n    steps:\n      - run: bash tests/test_b.sh\npermissions|' "$T/wf/w.yml"
# sel FILE...: run on the fixture, print jobs=
sel() {
  printf '%s\n' "$@" \
    | REPO_ROOT=$T python3 "$SEL" "$T/wf/w.yml"
}
t "grouped module -> its job" \
  '[ "$(sel modules/grp/mod1/x.sh)" = "jobs=[\"one\"]" ]'
t "one-level module -> its job" \
  '[ "$(sel modules/solo/tests/t.sh)" = "jobs=[\"solo\"]" ]'
t "helper named in a test -> that job" \
  '[ "$(sel tools/helper)" = "jobs=[\"a\"]" ]'
t "two files -> union, sorted" \
  '[ "$(sel tools/helper modules/solo/x)" = "jobs=[\"a\",\"solo\"]" ]'
t "unwatched file is ignored" \
  '[ "$(sel wiki/x.md tools/helper)" = "jobs=[\"a\"]" ]'
# A tool that reaches a module only by os.path.join (#799).
mkdir -p "$T/modules/grp/mod2"
echo 'p = os.path.join(H, "..", "modules", "solo")' >"$T/tools/joiner"
echo 'q = os.path.join(H, "modules", "grp", "mod2")' >"$T/tools/joiner2"
sed -i 's|^permissions: {}|  j:\n    steps:\n      - run: tools/joiner; tools/joiner2\npermissions: {}|' "$T/wf/w.yml"
t "module joined by a tool's os.path.join -> that job too" \
  '[ "$(sel modules/solo/x.py)" = "jobs=[\"j\",\"solo\"]" ]'
t "grouped module joined by a tool -> that job too" \
  '[ "$(sel modules/grp/mod2/x.py)" = "jobs=[\"j\"]" ]'
ALL='jobs=["*"]'
t "unclaimed file -> all" \
  '[ "$(sel modules/new/x)" = "$ALL" ]'
t "only unwatched files -> all" \
  '[ "$(sel wiki/x.md)" = "$ALL" ]'
t "workflow changed -> all" \
  '[ "$(sel wf/w.yml)" = "$ALL" ]'
t "this tool changed -> all" \
  '[ "$(sel tools/select-ci-jobs)" = "$ALL" ]'
t "no files -> all" '[ "$(sel)" = "$ALL" ]'
t "missing workflow -> all, exit 0" \
  '[ "$(echo x | python3 "$SEL" "$T/nope.yml" 2>/dev/null)" = "$ALL" ]'
t "no args -> all, exit 0" \
  '[ "$(python3 "$SEL" </dev/null 2>/dev/null)" = "$ALL" ]'

# Smoke: the real workflow.
W=$D/.github/workflows/test-modules.yml
real() { echo "$1" | REPO_ROOT=$D python3 "$SEL" "$W"; }
t "real: secretary -> secretary job" \
  'real tools/secretary | grep -q "\"secretary\""'
t "real: ask_rules.py selects secretary (and the comms-app job)" \
  'real modules/comms-app/ask_rules.py | grep -q "\"secretary\"" && real modules/comms-app/ask_rules.py | grep -q shellcheck'
t "real: secretary does not run ssh" \
  '! real tools/secretary | grep -q "\"ssh\""'
t "real: this test -> continuous-work" \
  'real tests/test_select_ci_jobs.sh | grep -q continuous-work'
t "import in a tool -> the job that runs it (#3497)" \
  '[ "$(sel tools/shared.py)" = "jobs=[\"b\"]" ]'
t "real: worker_card.py -> continuous-work-routing (#3497)" \
  'real tools/worker_card.py | grep -q continuous-work-routing'

echo "pass=$pass fail=$fail"
[ "$fail" = 0 ]
