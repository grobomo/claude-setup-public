# RCA: a gsu run died with the user's SSH session (#4779)
<!-- Index: RCA: gsu run died with the SSH session || #4779, part of #559 -->

Found: 2026-12-30, planner draft dl-8071d24a. Part of #559.

## Symptom
Run 20261230-132131 stopped at step 13, the Claude login prompt (#3382). The user's SSH session closed 13:23:57 CST, 2 min 44 s after login, while they fetched the login code in a browser. sshd logged no client-alive timeout (server rule: ClientAlive 60 x 3), so the phone side closed the link. The rerun was refused: "This plan already ran".

## 5 whys
1. Why did the run stop? gsu grant ran in the foreground of the SSH session; the hangup (SIGHUP) killed it.
2. Why foreground? gsu reads the terminal for yes and prompts, so it was built as a plain program, not a detachable session.
3. Why did the rerun fail? The plan hash is recorded at "yes" (v5, a plan runs once), so the half-run plan counts as ran.
4. Why does a step that waits on a human make this likely? A login code takes minutes; a phone link drops on app switch.
5. Why did nothing catch it? No test ever hung up the client mid-run.

## Options (rule 7)
- tmux (chosen): needs a terminal anyway, reattach is built in, the socket is root-only, already installed on the server.
- screen: same idea, older, less common now.
- systemd-run --pty: survives, but reattach needs extra plumbing and ties to a unit.
- nohup or setsid: survives, but no terminal to answer prompts.
Reddit: asked via broker (PR body). Community opinion is not yet in.

## System that prevents it
gsu grant on a terminal re-runs itself in a root-owned tmux session (socket in the log root, mode 700). Running gsu again while that session is live reattaches, before the plan-hash check. Only the user who started the run may reattach (recorded in session-owner). Test: modules/claude/gsu-run/tests/test_gsu_session.sh hangs up a client mid-prompt, reattaches, answers, checks the exit code, and refuses another user.
Proof signal: 0 gsu-fail items "stopped after the typed-input prompt" in 14 days after deploy.
