# 0049: the browser check skips in worker accounts where the image cannot exec
<!-- Index: RCA 0049: browser check skips when the image cannot exec || the lesson-726 fallback was never built into the tool -->

Found: 2026-12-29, card #4094 (planner draft dl-5b4c4c26, part of #1728), after PR 3583 (#3978) leaned on CI for its browser checks.

## Symptom
- `tools/check-comms-app-browser` printed `skipped: node cannot exec in image localhost/claude-browser in this account (#694, ...)` and exited 3. In PR 3583 the skip line appears in 3 comments (2026-12-29 06:59, 07:03 and 09:40 UTC), and 4 comments mention fix runs: each browser fix was checked only by CI (7-20 min a round trip).
- Measured for this card in claude2's account (2026-12-29): `podman run ... /pw/playwright/driver/node --version` fails with `exec container process (missing dynamic library?) ... No such file or directory`, rc 1; `/usr/bin/strings --version` in the image fails the same way. So the skip is not claude3-only.

## Per-account table

| Account | Preflight | Source |
|---|---|---|
| claude2 | fails, skipped | measured, this card |
| claude3 | fails, skipped | lesson 694, PR 3583 |
| claude4 | not measured | no access |
| claude5 | not measured | no such account on this host |
| claude6 | not measured | no such account on this host |

A worker cannot run commands in another worker's account (no sudo, home dirs are mode 0710), so claude4 is open; claude5 and claude6 run on other hosts (`getent passwd` finds them not here). After this change the answer matters less: an account where the preflight fails now runs the fallback instead of skipping. An account with no user namespace at all still skips, with its own line ("no user namespace").

## 5 whys
1. Why did the check skip? The preflight (`node --version` in the image) failed, and the tool's only answer to that was exit 3.
2. Why does the preflight fail? The kernel refuses exec of many image binaries inside the container (ENOENT though the files exist). The cause is still open (lesson 694: IMA or another LSM is the suspect; not readable as a worker).
3. Why was there no other way to run? Lesson 726 showed one: copies of the same files run on the host in a plain user namespace. But it was a hand recipe in a lesson ("whether to turn it into a tool is for the manager to decide"), and no card turned it into code.
4. Why did nobody notice the skip cost? Exit 3 is "say so in the PR", a legal outcome. Workers did say so, so each run looked correct, and the cost (CI round trips) shows only across runs.
5. Why did nothing catch it? No test or check counts skips. The test of the tool (`tests/test_check_comms_app_browser.sh` case 3d) asserted the skip as the wanted behaviour.

## Why the system let it happen
A workaround that lives only in a lesson is not used by the tool that needs it. "Skipped, say so" makes a missing capability look like a finished step.

## Fix (#4094)
- `tools/check-comms-app-browser`: when the preflight fails and `unshare -Urn true` works, copy Chromium and its libraries out of the image (`tools/lib/copy_browser_files.py`, DT_NEEDED walk, 249 libraries, about 400 MB in the run's temp dir, deleted at exit) and run the same `take-screenshots.sh` on the host in a loopback-only user namespace. It prints a `fallback:` line, not `skipped:`.
- `run-in-browser-image.sh` takes `CHROME_ARGS` (the fallback passes `--no-sandbox`: Chromium refuses to start as namespace root without it).
- The worktree copy now leaves out nested `.wt*` scratch worktrees (about 40 MB each, 18 of them here): during the first full run the shared disk filled up.
- `tests/test_browser_check_no_exec_skip.sh` fails if a failed preflight skips without trying the fallback (mutation `mode=files` -> `exit 3`: CAUGHT).

Proof in claude2's account: `tools/check-comms-app-browser --run modules/claude/role-agents/ux-walker/facts.py DIR` -> `fallback: ...`, `facts list: 19 boxes ...`, `comms-app browser check: passed`, rc 0, 14 s.

## Still open
- Fallback limits (as in lesson 726): no memory cap, no Chromium sandbox, host fonts (the `#1033` font FAIL and the layout FAILs that follow it). Compare FAILs with a run of main.
- A full run took about 8 min on a busy host (loadavg over 6 on 2 CPUs), over the default container life of 300 s. The busy-server rule raises it to 600 s.
- The root cause of #694 (lesson 694, "Still open").
