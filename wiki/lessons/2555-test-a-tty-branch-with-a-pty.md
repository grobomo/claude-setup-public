# Lesson: test an "stdin is a terminal" branch with a pty and a fake unix-socket hub (#2555)
Topics: testing shell-and-scripts
<!-- Index: Lesson 2555: test a tty branch with a pty -->

- A tool that picks its input by `sys.stdin.isatty()` is tested by giving the child the slave end of `pty.openpty()` as stdin, and a pipe for the other branch.
- A fake hub is a unix socket in a temp dir, one thread, `HUB_SOCKET` and `HUB_AGENT_TOKEN` in the child env. Assert the request line and token header the hub saw, so a mutation that drops the read fails the test (tools/run-mutation).
- Bad input must give one line on stderr and exit 2, never a traceback; assert the token is not in that line.
