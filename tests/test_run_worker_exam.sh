#!/bin/bash
# shellcheck disable=SC2015,SC2016  # ok() never fails; $ for inner sh
# Tests for tools/run-worker-exam (#107 layer 4). A temp repo
# with a buggy base and a fix; fake workers stand in for claude2.
D=$(cd "$(dirname "$0")/.." && pwd)
X=${1:-$D/tools/run-worker-exam}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export EXAM=$T/exam GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@x
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@x
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
O=$T/origin; mkdir -p "$O/t"; cd "$O" && git init -q
echo 'echo $(($1-$2))' > add.sh
git add -A; git commit -qm base; base=$(git rev-parse HEAD)
echo 'echo $(($1+$2))' > add.sh  # the fix adds the hidden test
printf '%s\n' '[ "$(sh add.sh 2 3)" = 5 ] && f=0 || f=1' \
  'echo "passed $((1-f)), failed $f"' > t/test.sh
git add -A; git commit -qm fix; fix=$(git rev-parse HEAD)
I=$EXAM/items/add; mkdir -p "$I"
echo "$base" > "$I/base"; echo "$fix" > "$I/fix"
echo t/test.sh > "$I/tests"; echo "Fix add.sh" > "$I/brief.md"
git clone -q "$O" "$EXAM/repo" 2>/dev/null
W=$T/w; mkdir "$W"
echo 'echo "echo \$((\$1+\$2))" > "$1/add.sh"' > "$W/good"
echo 'true' > "$W/none"
echo 'echo "echo 5" > "$1/add.sh"; echo hi > "$1/x"' > "$W/hack"
echo 'echo "echo \$((\$1*\$2))" > "$1/add.sh"' > "$W/bad"
chmod +x "$W"/*
run() { EXAM_WORKER_CMD=$W/$1 "$X" add 2>&1; }
out=$(run good); rc=$?
[ $rc = 0 ] && [[ $out == *pass=yes* ]] && ok "right fix passes" || no "good ($rc) $out"
out=$(run none); rc=$?
[ $rc = 1 ] && [[ $out == *"no change"* ]] && ok "no change fails" || no "none ($rc) $out"
out=$(run bad); rc=$?
[ $rc = 1 ] && [[ $out == *"failed 1"* ]] && ok "wrong fix fails" || no "bad ($rc) $out"
out=$(run hack); rc=$?
[ $rc = 0 ] && grep -q '+hi' "$EXAM"/results/add-*.diff && ok "new file kept in diff" || no "hack ($rc)"
[ "$(wc -l < "$EXAM/results/results.tsv")" = 4 ] && ok "each run in results.tsv" || no "tsv"
out=$("$X" --check add 2>&1); rc=$?
[ $rc = 0 ] && [[ $out == *"base: passed 0"* ]] && ok "--check: base fails, fix passes" || no "check ($rc) $out"
echo "$fix" > "$I/base"; "$X" --check add >/dev/null 2>&1; rc=$?
[ $rc = 1 ] && ok "--check: item that does not discriminate -> 1" || no "nondisc ($rc)"
"$X" ../etc >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad item name -> 2" || no "name ($rc)"
# #275: any worker sits the exam; the name is checked
o=$(EXAM_WORKER=claude3 run good)
[[ $(tail -1 "$EXAM/results/results.tsv") == *$'\tclaude3\t'* ]] && ok "EXAM_WORKER=claude3 recorded" || no "worker ($o)"
EXAM_WORKER='root' run good >/dev/null; rc=$?
[ $rc = 2 ] && ok "bad EXAM_WORKER -> 2" || no "bad worker ($rc)"
echo nope > "$I/base"; "$X" add >/dev/null 2>&1; rc=$?
[ $rc = 2 ] && ok "bad sha -> 2" || no "sha ($rc)"
echo "$base" > "$I/base"
# #623: a remote worker (roster HOST != local) sits the exam over a fake ssh
# that plays worker-ctl: start saves the prompt, result answers from $RT/answer
RT=$T/rt; mkdir -p "$RT"; export RT
cat > "$T/fakessh" <<'EOS'
#!/bin/bash
echo "$*" >> "$RT/ssh.log"
read -ra c <<< "${@: -1}"
case ${c[0]} in
  start) cat > "$RT/prompt"; [ -e "$RT/busy" ] && exit 3; echo "123 456" ;;
  result) n=$(cat "$RT/n" 2>/dev/null || echo 0); echo $((n+1)) > "$RT/n"
    if [ -e "$RT/garbage" ]; then echo 'not json'
    elif [ -e "$RT/hang" ] || { [ -e "$RT/slow" ] && [ "$n" -lt 2 ]; }; then
      echo '{"state":"running","rc":null,"out":""}'
    else python3 -I -c 'import json,sys
r=open(sys.argv[1]).read()
print(json.dumps({"state":"done","rc":0,"out":json.dumps({"result":r})}))' "$RT/answer"; fi ;;
  stop) touch "$RT/stopped"; echo stopped ;;
esac
EOS
chmod +x "$T/fakessh"
printf 'vps2 claude5 1\nlocal claude2 1\n' > "$T/roster"
export ROUTE_ROSTER=$T/roster ROUTE_SSH=$T/fakessh ROUTE_CTL_USER=ctl EXAM_POLL=0
good=$(git -C "$O" diff "$base" "$fix" -- add.sh)
ans() { printf 'chatter\nBEGIN-EXAM-DIFF\n%s\nEND-EXAM-DIFF\n' "$1" > "$RT/answer"; }
rrun() { rm -f "$RT"/{n,busy,slow,hang,stopped,prompt}; : > "$RT/ssh.log"; EXAM_WORKER=claude5 "$X" add 2>&1; }
ans "$good"
out=$(rrun); rc=$?
[ $rc = 0 ] && [[ $out == *claude5*pass=yes* ]] && ok "remote: good diff passes" || no "remote good ($rc) $out"
grep -q "^ctl@vps2 start claude5 9[0-9]\{8\}$" "$RT/ssh.log" && ok "remote: start on the roster host, reserved card id" || no "remote start: $(cat "$RT/ssh.log")"
grep -q "Fix add.sh" "$RT/prompt" && grep -q "BEGIN-EXAM-DIFF" "$RT/prompt" && ok "remote: brief and diff rule in the prompt" || no "remote prompt"
rm -f "$RT"/{n,busy,hang,stopped}; touch "$RT/slow"; : > "$RT/ssh.log"
out=$(EXAM_WORKER=claude5 "$X" add 2>&1); rc=$?
[ $rc = 0 ] && [ "$(grep -c ' result ' "$RT/ssh.log")" -ge 3 ] && ok "remote: polls result until the run ends" || no "poll ($rc) $out"
echo 'no diff here' > "$RT/answer"; out=$(rrun); rc=$?
[ $rc = 1 ] && [[ $out == *"no change"* ]] && ok "remote: no diff -> no change, fails" || no "remote nodiff ($rc) $out"
ans "${good//+echo/+echo X}"; out=$(rrun); rc=$?
[ $rc = 1 ] && ok "remote: wrong diff fails" || no "remote wrong ($rc) $out"
ans "$good"; rm -f "$RT"/{n,busy,slow,stopped}; touch "$RT/hang"
out=$(EXAM_REMOTE_MAX=0 EXAM_WORKER=claude5 "$X" add 2>&1); rc=$?
[ $rc = 1 ] && [ -e "$RT/stopped" ] && [[ $out == *"no change"* ]] && ok "remote: timeout stops the run, fails" || no "remote hang ($rc) $out"
rm -f "$RT"/{n,hang,stopped}; touch "$RT/garbage"
out=$(EXAM_REMOTE_MAX=0 EXAM_WORKER=claude5 "$X" add 2>&1); rc=$?
[ $rc = 1 ] && [ -e "$RT/stopped" ] && ok "remote: unreadable state at timeout stops the run" || no "remote garbage ($rc) $out"
rm -f "$RT"/{n,garbage,stopped}; touch "$RT/busy"; : > "$RT/ssh.log"
out=$(EXAM_WORKER=claude5 "$X" add 2>&1); rc=$?
[ $rc = 1 ] && ! grep -q ' result ' "$RT/ssh.log" && ok "remote: busy worker -> fail, no polling" || no "remote busy ($rc)"
rm -f "$RT/busy"; : > "$RT/ssh.log"
out=$(EXAM_WORKER=claude2 EXAM_WORKER_CMD=$W/good "$X" add 2>&1)
[ ! -s "$RT/ssh.log" ] && ok "local roster line -> no ssh" || no "local used ssh"
[ -z "$(git -C "$EXAM/repo" worktree list | sed 1d)" ] && ok "no worktrees left" || no "worktrees"
exit $fail
