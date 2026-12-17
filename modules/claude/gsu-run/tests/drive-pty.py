#!/usr/bin/env python3
"""Type answers like a person (#107): run CMD on a new pty; each time
the output shows PROMPT, wait a moment, then type ANSWER + Enter.
Prints all output; exits with CMD's exit code.
Usage: drive-pty.py PROMPT ANSWER [PROMPT ANSWER ...] -- CMD ...
(Piping answers in is not the same: they arrive before "stty -echo"
and the pty echoes a password into the log.)
#372: killed by SIGTERM (e.g. timeout(1)), it still prints what it
read so far and exits 124, so a hang shows its output, not "out: ".
"""
import os
import pty
import signal
import sys
import time

i = sys.argv.index("--")
pairs, cmd = sys.argv[1:i], sys.argv[i + 1:]
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
buf = out = b""


def show(code):
    sys.stdout.write(out.decode(errors="replace"))
    sys.stdout.flush()
    os._exit(code)


signal.signal(signal.SIGTERM, lambda *_: show(124))
while True:
    try:
        d = os.read(fd, 1024)
    except OSError:
        break
    if not d:
        break
    buf += d
    out += d
    if pairs and pairs[0].encode() in buf:
        time.sleep(0.3)
        os.write(fd, pairs[1].encode() + b"\n")
        pairs, buf = pairs[2:], b""
_, st = os.waitpid(pid, 0)
show(os.waitstatus_to_exitcode(st))
