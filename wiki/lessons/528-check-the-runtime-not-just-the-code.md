# Lesson: before wiring a check into a runner, check the runner's limits and the target's environment, not only the check's code (#528)

The card read like one small script: screenshot the app pages, ask Haiku, fail on BROKEN. The script and its tests took little time. What made it unsafe to switch on were three facts outside the script, each found by reading one file or running one command:
- The health runner kills every check after `HEALTH_TIMEOUT` (default 20 s, in `run-health-checks.py`). A model call with seven images does not finish in 20 s, so the check would always fail with "timeout".
- The CI screenshots (#513) work because CI installs Playwright and Chrome. The server has neither (`python3 -c 'import playwright'` fails, `rpm -q chromium` says not installed). "Reuse the CI helper" silently assumed CI's environment.
- The live app has a TOTP login (`login_gate.py`). A browser with no session would screenshot the login page seven times and call it OK.

So the PR ships the check off (commented out in `checks.conf`) and names the three blockers. Turning it on with any of them open would page the user with a P1 card that says nothing useful, or worse, pass while checking nothing.

Rule: for any new job, list where it will run (scheduler limits: timeout, lock, memory), what it needs installed there, and what stands between it and its target (login, network). Check each one with a command before you turn the job on.

Check:

```
M=modules/monitoring/health-checks
grep -n HEALTH_TIMEOUT $M/*.py
grep -n app-pages $M/checks.conf
```
