#!/usr/bin/env python3
"""Type keys into a pager on a new pty (#558): run CMD; once the
output shows READY, send each KEYS argument (as is, 0.5 s apart),
then send "q" every 0.5 s until CMD exits. Unlike drive-pty.py it
does not wait for a prompt after each answer, so an error message
in place of the prompt (e.g. "Command not available") cannot hang
it. Prints all output; exits with CMD's exit code, or 124 after
DEADLINE seconds (CMD is then killed).
Usage: send-keys-pty.py READY KEYS [KEYS ...] -- CMD ...
"""
import os
import pty
import select
import signal
import sys
import time

DEADLINE = 20
i = sys.argv.index("--")
ready, keys, cmd = sys.argv[1].encode(), sys.argv[2:i], sys.argv[i + 1:]
pid, fd = pty.fork()
if pid == 0:
    os.execvp(cmd[0], cmd)
out = b""
start = time.time()
sent = False
next_send = 0.0
code = None
while time.time() - start < DEADLINE:
    r, _, _ = select.select([fd], [], [], 0.1)
    if r:
        try:
            d = os.read(fd, 1024)
        except OSError:
            d = b""
        if not d:
            break
        out += d
    if not sent and ready in out:
        sent, next_send = True, time.time() + 0.3
    now = time.time()
    if sent and now >= next_send:
        k = keys.pop(0) if keys else "q"
        try:
            os.write(fd, k.encode())
        except OSError:
            pass
        next_send = now + 0.5
    done, st = os.waitpid(pid, os.WNOHANG)
    if done:
        code = os.waitstatus_to_exitcode(st)
        break
if code is None:
    code = 124
    try:
        os.killpg(pid, signal.SIGKILL)
    except OSError:
        pass
    try:
        _, st = os.waitpid(pid, 0)
        if time.time() - start < DEADLINE:
            code = os.waitstatus_to_exitcode(st)
    except OSError:
        pass
sys.stdout.write(out.decode(errors="replace"))
sys.stdout.flush()
sys.exit(code)
