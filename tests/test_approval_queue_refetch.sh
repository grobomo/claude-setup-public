#!/bin/bash
# #2444: check_main_is_remote_main fetches once more when the remote's
# main moved between the fetch and ls-remote (a merge landing). Fake
# git on PATH: "fetch" copies the remote sha (file remote) to local
# (file local), "ls-remote" bumps the remote MOVES times first.
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
pass=0 fail=0
t() { if eval "$2"; then echo "ok   $1"; pass=$((pass+1)); else echo "FAIL $1"; echo "     out: ${out:-}"; fail=$((fail+1)); fi; }
mkdir "$T/bin"
cat > "$T/bin/git" <<'G'
#!/bin/bash
S=$FAKE_STATE; shift 2  # drop -C DIR
case $1 in
fetch) echo x >> "$S/fetches"
  n=$(wc -l < "$S/fetches")
  [ "$n" -ge "${FETCH_FAIL_AT:-99}" ] && { echo boom >&2; exit 1; }
  cp "$S/remote" "$S/local" ;;
ls-remote) m=$(cat "$S/moves")
  if [ "$m" -gt 0 ]; then echo $((m-1)) > "$S/moves"
    echo "b$(cat "$S/remote")" > "$S/remote"; fi
  printf '%s\trefs/heads/main\n' "$(cat "$S/remote")" ;;
rev-parse) cat "$S/local" ;;
*) exit 2 ;;
esac
G
chmod +x "$T/bin/git"
run() {  # MOVES [FETCH_FAIL_AT]: call the check, print rc + stderr
  rm -rf "$T/s"; mkdir "$T/s"; echo aaaaaaaa > "$T/s/remote"
  echo "$1" > "$T/s/moves"
  PATH=$T/bin:$PATH FAKE_STATE=$T/s FETCH_FAIL_AT=${2:-99} \
  STATE_DIR=$T/st FETCH_LOCK_WAIT=1 python3 -I -c '
import sys, importlib.machinery as m, importlib.util as u
l = m.SourceFileLoader("aq", sys.argv[1])
s = u.spec_from_loader("aq", l); q = u.module_from_spec(s)
l.exec_module(q); q.check_main_is_remote_main(); print("passed")
' "$D/tools/approval-queue" 2>&1; echo "rc=$?"
}
out=$(run 0)
t "(0) no move: passes with one fetch" '[[ $out == *passed*rc=0* ]] && [ "$(wc -l < "$T/s/fetches")" = 1 ]'
out=$(run 1)
t "(a) remote moves once: re-fetch, passes" '[[ $out == *passed*rc=0* ]] && [ "$(wc -l < "$T/s/fetches")" = 2 ]'
out=$(run 9)
t "(b) moves every check: same refusal" '[[ $out == *"origin/main differs from the remote'"'"'s main ("*"): refused"*rc=1* ]] && [[ $out != *passed* ]]'
out=$(run 1 2)
t "(c) second fetch fails: refused" '[[ $out == *"git fetch failed: boom: refused"*rc=1* ]] && [[ $out != *passed* ]]'
echo "pass=$pass fail=$fail"; [ "$fail" = 0 ]
