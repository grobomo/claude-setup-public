#!/usr/bin/env bash
. "$(dirname "$0")/../../../../tests/lib/hermetic-header.sh"
# #4779: a gsu run survives a dropped SSH client and gsu again
# reattaches. Tests the session block of claude-sudo-window.sh
# (cut out by its begin/end markers), no root: a real tmux on
# ptys. Steps: start a run that asks for input, hang up the
# client, check the run is alive, reattach as the same user,
# answer, check the exit code; another user is refused.
# Usage: bash tests/test_gsu_session.sh [SCRIPT]
set -u
HERE=$(cd "$(dirname "$0")/.." && pwd)
SRC=${1:-$HERE/claude-sudo-window.sh}
command -v tmux >/dev/null || { echo "SKIP: no tmux"; exit 0; }
T=$(mktemp -d); trap 'tmux -S "$T/d/tmux.sock" kill-server 2>/dev/null; rm -rf "$T"' EXIT
mkdir "$T/d"
{ echo 'say() { for t in "$@"; do echo "$t"; done; }'
  echo 'box() { for t in "$@"; do echo " $t"; done; }'
  echo 'fail() { box "PROBLEM:" "$@"; exit 1; }'
  sed -n '/^# --- gsu session (v18, #4779) begin/,/^# --- gsu session end/p' "$SRC"
  echo 'session_wrap "$1" "$2" sh "$3"'
  echo 'echo "not wrapped"; exit 9'
} > "$T/h.sh"
cat > "$T/run.sh" <<'EOS'
echo "PROMPT-ready"
read -r a
echo "GOT-$a"
exit 7
EOS
grep -q '^session_wrap()' "$T/h.sh" || { echo "FAIL  0 block not found"; exit 1; }
python3 -I - "$T" <<'PY'
import os, pty, signal, subprocess, sys, time, select
T = sys.argv[1]
ok = True
def check(name, cond, out=""):
    global ok
    print(("PASS  " if cond else "FAIL  ") + name)
    if not cond:
        ok = False
        print("      out:", out[-300:])
def spawn(owner):
    pid, fd = pty.fork()
    if pid == 0:
        os.environ["TERM"] = "xterm"
        os.execvp("bash", ["bash", T + "/h.sh", T + "/d", owner, T + "/run.sh"])
    return pid, fd
def until(fd, text, secs=10):
    buf = b""; end = time.time() + secs
    while time.time() < end and text.encode() not in buf:
        if select.select([fd], [], [], 0.2)[0]:
            try:
                d = os.read(fd, 4096)
            except OSError:
                break
            if not d:
                break
            buf += d
    return buf.decode(errors="replace")
def live():
    return subprocess.run(["tmux", "-S", T + "/d/tmux.sock", "has-session", "-t", "gsu"],
                          capture_output=True).returncode == 0
pid, fd = spawn("alice")
out = until(fd, "PROMPT-ready")
check("1 run starts in a session and asks", "PROMPT-ready" in out, out)
os.kill(pid, signal.SIGHUP); os.waitpid(pid, 0); os.close(fd)   # the link drops
time.sleep(1)
check("2 the run is alive after the client hung up", live())
pid, fd = spawn("bob")
out = until(fd, "another user", 5)
os.kill(pid, signal.SIGKILL); os.waitpid(pid, 0)
check("3 another user is refused, run stays live", "another user" in out and live(), out)
pid, fd = spawn("alice")
until(fd, "reattaching")
time.sleep(1)
os.write(fd, b"hello\r")
out = until(fd, "not wrapped", 8)
try:
    os.kill(pid, signal.SIGKILL)   # a hung client must not hang the test
except OSError:
    pass
_, st = os.waitpid(pid, 0)
check("4 same user reattaches, answers, run ends with its exit code 7",
      os.waitstatus_to_exitcode(st) == 7 and not live(), out)
sys.exit(0 if ok else 1)
PY
