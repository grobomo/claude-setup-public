# Lesson: a run that waits on a human must live in a session, not the SSH client (#4779)
Topics: security testing

A foreground program dies with its SSH client (SIGHUP). If it needs a terminal for prompts, use tmux (reattach built in), not nohup. Reattach must come before any "already ran" check, and must check the owner. Test it by killing the client on a pty, not by reasoning.
