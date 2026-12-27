#!/bin/bash
# write-deadman-github-token (#3570): token typed on a pty reaches the fake
# ssh only on stdin; the remote file ends 0600.
cd "$(dirname "$0")/../.." || exit 1
S=$PWD/modules/deadman/write-deadman-github-token
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
fail=0
bad() { echo "FAIL: $*"; fail=1; }
mkdir "$W/bin" "$W/home" "$W/remote"
cat >"$W/bin/ssh" <<'FAKE'
#!/bin/bash
echo "$*" >>"$W/argv"
echo x >>"$W/calls"
while [[ $1 == -* ]]; do [ "$1" = -o ] && shift; shift; done
shift
tee -a "$W/stdin" | HOME=$W/remote sh -c "$*"
FAKE
chmod +x "$W/bin/ssh"
T=ghp_Secret123token
cat >"$W/pty.py" <<'PY'
import os, pty, sys, time
pid, fd = pty.fork()
if pid == 0:
    os.execv(sys.argv[1], sys.argv[1:])
time.sleep(0.5)
os.write(fd, (os.environ["TOK"] + "\n").encode())
out = b""
while True:
    try:
        d = os.read(fd, 1024)
    except OSError:
        break
    if not d:
        break
    out += d
sys.stdout.buffer.write(out)
_, st = os.waitpid(pid, 0)
sys.exit(os.waitstatus_to_exitcode(st))
PY
run() { env W="$W" TOK="$T" PATH="$W/bin:$PATH" HOME="$W/home" "$@"; }
out=$(run python3 -I "$W/pty.py" "$S" vps 2>&1) || bad "pty run: $out"
grep -qF "$T" <<<"$out" && bad "token in output"
grep -qF "$T" "$W/argv" && bad "token in argv"
grep -q vps "$W/argv" || bad "target not in argv"
grep -qF "$T" "$W/stdin" || bad "token not on stdin"
F=$W/remote/.config/claude-vps/github-token
[ "$(cat "$F")" = "$T" ] || bad "remote content"
[ "$(stat -c %a "$F")" = 600 ] || bad "file mode $(stat -c %a "$F")"
rm -f "$W/argv"
echo "$T" | run DEADMAN_HOST=envhost "$S" >/dev/null 2>&1 || bad "env run"
grep -q envhost "$W/argv" || bad "DEADMAN_HOST not used"
n=$(wc -l <"$W/calls")
echo | run "$S" vps >/dev/null 2>&1
[ $? = 2 ] || bad "empty not exit 2"
echo "$T" | run env -u DEADMAN_HOST "$S" >/dev/null 2>&1
[ $? = 2 ] || bad "no target not exit 2"
[ "$(wc -l <"$W/calls")" = "$n" ] || bad "bad input called ssh"
[ $fail = 0 ] && echo "ok: write-deadman-github-token"
exit $fail
