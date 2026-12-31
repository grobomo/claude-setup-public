#!/bin/bash
# #4484: tools/new-rca-page scaffolds an RCA page that passes the pain checks
# on the first push, and fails (tool --check and pre-push hook) without rows.
set -u
. "$(dirname "$0")/lib/hermetic-header.sh"
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
# a temp clone: only what the checks read
fresh() {
  rm -rf "$T/c"; mkdir -p "$T/c/tools" "$T/c/modules" "$T/c/tests" "$T/c/wiki"
  cp "$R/tools/new-rca-page" "$T/c/tools/"
  cp -r "$R/modules/pain" "$R/modules/hub" "$T/c/modules/"
  cp -r "$R/tests/pain" "$R/tests/harness" "$T/c/tests/"
  cp -r "$R/wiki/rca" "$T/c/wiki/"
  find "$T/c" -name __pycache__ -prune -exec rm -rf {} +
}
mk() { (cd "$T/c" && python3 tools/new-rca-page --number 9990 demo-page ci_failing --text "demo symptom"); }

fresh
if mk >"$T/o1" 2>&1; then ok "scaffold: page, rows, scenario pass the checks"
else bad "scaffold: $(tail -8 "$T/o1")"; fi
if [ -f "$T/c/wiki/rca/9990-demo-page.md" ] && [ -d "$T/c/tests/harness/scenarios/pain-9990-ci-failing" ]
then ok "page and scenario dir exist"; else bad "page or scenario dir missing"; fi
if [ -f "$T/c/modules/pain/rcas.d/9990.json" ]; then ok "rcas.d/9990.json written"; else bad "no rcas.d/9990.json"; fi
if cmp -s "$R/modules/pain/catalog.json" "$T/c/modules/pain/catalog.json" &&
   cmp -s "$R/tests/pain/test_catalog.py" "$T/c/tests/pain/test_catalog.py" &&
   { cmp -s "$R/tests/pain/rca-signals.json" "$T/c/tests/pain/rca-signals.json" 2>/dev/null ||
     [ ! -e "$R/tests/pain/rca-signals.json" ]; }; then ok "catalog.json and test_catalog.py unchanged"
else bad "scaffold edited a retired shared file"; fi
if grep -q '^<!-- Index: ' "$T/c/wiki/rca/9990-demo-page.md"; then ok "page has the Index line"; else bad "no Index line"; fi

# unknown kind: refused, nothing written
fresh
if (cd "$T/c" && python3 tools/new-rca-page --number 9990 x no_such_kind --text t) >"$T/o2" 2>&1; then
  bad "unknown kind accepted"
elif [ ! -e "$T/c/wiki/rca/9990-x.md" ]; then ok "unknown kind refused, nothing written"
else bad "unknown kind left a page"; fi

# a bare page (what workers wrote by hand) fails --check with the fix hint
fresh
printf '# RCA: bare\n<!-- Index: RCA: bare || x -->\n' > "$T/c/wiki/rca/9991-bare.md"
if (cd "$T/c" && python3 tools/new-rca-page --check) >"$T/o3" 2>&1; then bad "bare page passed --check"
elif grep -q 'tools/new-rca-page SLUG KIND' "$T/o3"; then ok "bare page fails --check with the hint"
else bad "bare page failed without hint: $(tail -5 "$T/o3")"; fi

# each missing piece alone fails --check
for piece in rcasd scenario; do
  fresh; mk >/dev/null 2>&1
  case $piece in
    rcasd) rm -f "$T/c/modules/pain/rcas.d/9990.json" ;;
    scenario) rm -rf "$T/c/tests/harness/scenarios/pain-9990-ci-failing" ;;
  esac
  if (cd "$T/c" && python3 tools/new-rca-page --check) >"$T/o4" 2>&1; then bad "no $piece: --check passed"
  else ok "no $piece: --check fails"; fi
done

# pre-push hook: refuses a pushed bare page, accepts a scaffolded one
hook() {  # $1 = dir name already holding the change; prints hook exit code
  (cd "$T/c" && git add -A >/dev/null && git -c user.name=t -c user.email=t@x commit -qm change &&
   printf 'refs/heads/b %s refs/heads/b %s\n' "$(git rev-parse HEAD)" "$(printf 0%.0s {1..40})" |
   env -u GIT_DIR PRE_PUSH_BASE=base PRE_PUSH_RUNNER=/bin/true bash "$R/.githooks/pre-push") >"$T/oh" 2>&1
}
fresh
(cd "$T/c" && git init -q && git add -A && git -c user.name=t -c user.email=t@x commit -qm base && git tag base)
printf '# RCA: bare\n<!-- Index: RCA: bare || x -->\n' > "$T/c/wiki/rca/9991-bare.md"
if hook; then bad "hook accepted a bare page"
elif grep -q 'pain checks for the RCA pages failed' "$T/oh"; then ok "hook refuses a bare page"
else bad "hook refused for another reason: $(tail -5 "$T/oh")"; fi
(cd "$T/c" && git reset -q --hard base && git clean -fdq)
mk >/dev/null 2>&1
if hook; then ok "hook accepts a scaffolded page"; else bad "hook refused a scaffolded page: $(tail -8 "$T/oh")"; fi

exit $fail
