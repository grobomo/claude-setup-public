# Lesson: a tmux test over ssh needs a real terminal and TERM, and the stand-in process shows as coreutils (#4423)
Topics: testing shell-and-scripts

To test "the ssh client dies, the session survives", give ssh a terminal with `script -qfc "ssh -tt HOST" /dev/null < FIFO`, set `TERM=xterm-256color` for it (with no usable TERM tmux prints "terminal does not support clear" and starts nothing, while the checks on a bare shell still pass), and kill the client with `pkill -9 -f`. Check the session with `tmux list-sessions` in a second, terminal-less login. On AlmaLinux 10 a `sleep 7777` has the cmdline `coreutils --coreutils-prog-shebang=sleep /usr/bin/sleep 7777`: match the tail, not the whole line. A new sshd test user needs a password hash (`chpasswd`), or sshd refuses the locked account even with a key.

Check: the test fails when the session box in the guide is changed (tools/run-mutation).
