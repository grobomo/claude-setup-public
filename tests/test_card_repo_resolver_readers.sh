#!/bin/bash
# shellcheck disable=SC2016  # checks are eval strings
# B9b (#1697): check-queued-cards reads PRs in the worker repo;
# report-ci-health posts to the manager repo. Split: worker o/work,
# manager o/mgr. Fake gh, board and secretary log their calls.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/st" "$T/home"
cat >"$T/bin/gh" <<X
#!/bin/bash
echo "\$*" >>"$T/gh.log"
[ "\$1 \$2" = "pr list" ] && echo '[]'
if [[ "\$*" =~ runs/([0-9]+)/jobs ]]; then cat "$D/tests/fixtures/ci-health/jobs-\${BASH_REMATCH[1]}.json"; elif [[ "\$*" == *actions/runs* ]]; then cat "$D/tests/fixtures/ci-health/runs.json"; fi
X
printf '#!/bin/sh\necho "[]"\n' >"$T/bin/cards"
printf '#!/bin/sh\necho "$*" >>"%s/sec.log"\n' "$T" >"$T/bin/secretary"
printf '#!/bin/sh\ncase $1 in list) ;; add) echo "#901 added";; is-open) exit 1;; esac\n' >"$T/bin/board"
chmod +x "$T/bin/"*
export GH=$T/bin/gh BOARD=$T/bin/board SECRETARY=$T/bin/secretary
export CARDS_CMD=$T/bin/cards STATE_DIR=$T/st HOME=$T/home NOW=1797422400
export BOARD_CONFIG=/nonexistent REPO=o/work MANAGER_REPO=o/mgr CI_REPO=o/ci

"$D/tools/check-queued-cards" >/dev/null 2>&1
t "queued check: PRs from the worker repo" 'grep -q -- "-R o/work" "$T/gh.log" && ! grep -q "o/mgr" "$T/gh.log"'

rm -f "$T/gh.log"; (unset MANAGER_REPO; "$D/tools/check-queued-cards" >/dev/null 2>&1)
t "no split: worker repo still" 'grep -q -- "-R o/work" "$T/gh.log"'

printf '{"t":1796817600,"filed":{"key":"ci / unit","card":70,"m":{"flaky":2,"fail":20.0}}}\n' >"$T/st/ci-health.jsonl"
"$D/tools/report-ci-health" --file >/dev/null 2>&1
t "ci health: comment goes to the manager repo" 'grep -q "^say o/mgr#70 " "$T/sec.log"'
rm -f "$T/sec.log"; printf '{"t":1796817600,"filed":{"key":"ci / unit","card":70,"m":{"flaky":2,"fail":20.0}}}\n' >"$T/st/ci-health.jsonl"; (unset MANAGER_REPO; "$D/tools/report-ci-health" --file >/dev/null 2>&1)
t "no split: comment goes to the worker repo" 'grep -q "^say o/work#70 " "$T/sec.log"'

t "audit lists neither tool, allowlist has no line" '! "$D/tools/check-card-repo-audit" --list | grep -qE "check-queued-cards|report-ci-health" && ! grep -qE "check-queued-cards|report-ci-health" "$D/tools/card-repo-audit.allowlist"'
echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
