#!/bin/bash
# shellcheck disable=SC2016,SC2034  # eval strings; rc read in them
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4895: an untouched pinned gsu-file source skips the word and path checks only.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
RV=$D/tools/review-worker-pr
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1)); fi; }
mkdir -p "$T/bin" "$T/g" "$T/nogit"
printf "REPO=o/r\nPUBLIC_REPO=o/p\n" >"$T/board.env"
export BOARD_CONFIG=$T/board.env REVIEW_DIR=$T/out ROUTE_OWNER=owner
export REFUSALS_LOG=$T/ref.jsonl ROUTE_OUT=$T/routes
export CLAUDE_BIN=$T/bin/claude GRADE_CMD=$T/bin/grade EVIDENCE_CMD=/bin/true
export APPROVE_CMD=$T/bin/approve
export REVIEW_GIT_DIR=$T/g
unset REPO AUTO_APPROVE PROTECTED_REVIEW
G() { git -C "$T/g" -c user.name=t -c user.email=t@example.com "$@"; }
G init -q
mkdir -p "$T/g/wiki/queue" "$T/g/modules"
echo 'echo hi' >"$T/g/modules/a.sh"
SHA=$(sha256sum "$T/g/modules/a.sh" | cut -d' ' -f1)
steps() { printf 'gsu-file modules/a.sh /opt/x/a.sh %s\n' "$1" >"$T/g/wiki/queue/9.steps"; }
head_of() { G add -A; G commit -qm "$1"; G rev-parse HEAD; }
cat >"$T/bin/gh" <<EOT
#!/bin/bash
case "\$1 \$2" in
  "pr view") echo "\$*" | grep -q -- " -R o/p " || { echo "fatal: not a git repository" >&2; exit 1; }
    if echo "\$*" | grep -q statusCheckRollup; then cat "$T/ci.json"; else cat "$T/pr.json"; fi ;;
  "pr diff") printf 'diff --git a/x b/x\n+line\n' ;;
  "issue view") echo '{"title":"Card","body":"Body","comments":[]}' ;;
  "api user") echo owner ;;
  *) exit 1 ;;
esac
EOT
printf '#!/bin/bash\necho "grade 7/7"\n' >"$T/bin/grade"
printf '#!/bin/bash\necho "$@" >%s/approve.args\n' "$T" >"$T/bin/approve"
printf '#!/bin/bash\ncat >/dev/null\necho x >>%s/claude.calls\ncat %s/claude.out\n' "$T" "$T" >"$T/bin/claude"
chmod +x "$T/bin/"*
export PATH=$T/bin:$PATH
echo '{"is_error":false,"structured_output":{"verdict":"no-blocking-findings","fixes":[]}}' >"$T/claude.out"
run() {
  printf '{"number":12,"title":"#133 x","body":"design","headRefName":"claude2/133-x","headRefOid":"%s","state":"OPEN","files":[{"path":"wiki/queue/9.steps"}%s],"comments":[]}\n' "$1" "${TOUCH:-}" >"$T/pr.json"
  printf '{"headRefOid":"%s","statusCheckRollup":[{"name":"ci","conclusion":"%s"}]}\n' "$1" "${CI_RES:-SUCCESS}" >"$T/ci.json"
  rm -rf "$T/approve.args" "$T/claude.calls"
  (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?
}
run_noci() { rm -f "$T/ci.json"; (cd "$T/nogit" && "$RV" 12 >"$T/o" 2>"$T/e"); rc=$?; }
fx() { grep -h "" "$REVIEW_DIR"/pr-12-*.md 2>/dev/null; }
pin() { printf 'gsu-file modules/a.sh /opt/x/a.sh %s\n' "$(sha256sum "$T/g/modules/a.sh" | cut -d' ' -f1)" >"$T/g/wiki/queue/9.steps"; }
TOUCH=''
printf 'password = os.environ["P"]\nsecret: x\nHOME=/home/app\n' >"$T/g/modules/a.sh"; pin; H=$(head_of code)
run "$H"
t "code words in an untouched pinned source: approved" '[ $rc = 0 ] && grep -qx "verdict: no-blocking-findings" "$T/o"'
TOUCH=',{"path":"modules/a.sh"}'
run "$H"
t "same code words in a source the PR changes: changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "a.sh: has a secret"'
printf 'HOME=/home/app\n' >"$T/g/modules/a.sh"; pin; H=$(head_of home)
run "$H"
t "home path in a changed source: changes" 'grep -qx "verdict: changes" "$T/o"'
TOUCH=''
printf 'k = "sk-abc"\n' >"$T/g/modules/a.sh"; pin; H=$(head_of sk)
run "$H"
t "short sk- key in an untouched source: changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "a.sh: has a secret"'
printf 'k = "ghp_abcdefghij1234"\n' >"$T/g/modules/a.sh"; pin; H=$(head_of tok)
run "$H"
t "literal token in an untouched source: changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "a.sh: has a secret"'
printf -- '%s RSA PRIVATE KEY-----\n' '-----BEGIN' >"$T/g/modules/a.sh"; pin; H=$(head_of key)
run "$H"
t "private key in an untouched source: changes" 'grep -qx "verdict: changes" "$T/o"'
echo 'echo hi' >"$T/g/modules/a.sh"; printf 'password = x\n# gsu-file modules/a.sh /opt/x/a.sh\n' >"$T/g/wiki/queue/9.steps"; H=$(head_of steps)
run "$H"
t "code word in the steps file itself: still changes" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "9.steps: has a secret"'
# reviewer points: path shapes, a full file list, and the two regexes
printf 'R=/root/x\nU=/Users/y\n' >"$T/g/modules/a.sh"; pin; H=$(head_of paths)
run "$H"
t "/root/ and /Users/ in an untouched pinned source: approved" '[ $rc = 0 ] && grep -qx "verdict: no-blocking-findings" "$T/o"'
TOUCH=',{"path":"./modules//a.sh"}'
run "$H"
t "changed source named ./modules//a.sh (path format): full scan" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "a.sh: has a secret"'
TOUCH=$(for i in $(seq 1 100); do printf ',{"path":"other/f%s"}' "$i"; done)
run "$H"
t "file list at the 100 cap may be cut: full scan" 'grep -qx "verdict: changes" "$T/o" && fx | grep -q "a.sh: has a secret"'
TOUCH=''
t "SECRET_VALUE is SECRET minus the words (no drift)" 'python3 -I -c "
import importlib.machinery as m, importlib.util as u, sys
l=m.SourceFileLoader(\"rv\", sys.argv[1]); sp=u.spec_from_loader(\"rv\", l); r=u.module_from_spec(sp); l.exec_module(r)
sys.exit(0 if r.SECRET.pattern.startswith(r.SECRET_VALUE.pattern + \"|\") and r.SECRET.flags == r.SECRET_VALUE.flags else 1)" "$RV"'
echo "passed $pass failed $fail"
[ "$fail" = 0 ]
