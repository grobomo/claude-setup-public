# Lesson: after `tmux kill-server`, never reuse the same socket name at once: the dying server unlinks the new server's socket (#2005)
Topics: testing shell-and-scripts

What happened: the wake-idle test restarted its private tmux server with `tm kill-server; tm new-session ...` on the same `-L` socket name. About 1 run in 20 (more under load), the next case saw "no server running" and Z2/Z3 failed.

Why: `kill-server` returns as soon as the server got the message, before it exits. On exit the old server unlinks its socket path. If the new server already bound that same path, the old one deletes it: the new server runs on, but nobody can reach it. A loop of 200 kill/new pairs on one socket lost the session 2-3 times.

Fix: give each restart a new socket name (`wake$$-N`), so a dying server can only remove its own file. No sleep or retry needed. Waiting for the old PID to exit also works, but needs a timeout loop and is slower under load.

How to apply: any test that restarts tmux (or any daemon that unlinks its socket on exit) should use a fresh socket path per restart, not wait-and-hope.
