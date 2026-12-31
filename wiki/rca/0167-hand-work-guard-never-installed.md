<!-- Index: RCA 0167: the manager hand-work guard was merged but never installed || #4682 -->
# RCA 0167: the hand-work guard was merged but never installed

Topics: workers testing

Symptom: the manager hand-wrote a PR send-back (PR 4160, 2026-12-31T20:29:20Z, "Changes needed at e62b4b0") although the guard of #4380 was merged. `grep -c hand-work ~/.claude/settings.json` on the manager host gave 0 (#4682).

Cause chain (5 whys):
1. Why was the send-back posted? A router item asked "Review it, fix it, or post a new changes review", and nothing refused the post.
2. Why did nothing refuse it? The hook that denies `tools/secretary say` with "manager: changes" was not in the manager's settings.json.
3. Why not installed? Only a person running install-manager-hand-work-guard.sh adds it. deploy-main re-ran installers only if they carry a `# deploy-rerun: run` marker (#1900), and this one had none, so a deploy only warned "run it by hand".
4. Why was it not noticed? The #4380 test step was an ok|problem ask to the user; no worker checked the live file.
5. Why could it stay missing? Nothing compares the manager's settings.json with the hooks it should have, so a missing hook never alarmed.

Fix (decision 0327): the installer gets the marker, and deploy-main step 7i runs tools/ensure-manager-hand-work-guard after every deploy: a missing hook is put back, a failure warns in the deploy log. Tests: tests/test_ensure_manager_hand_work_guard.sh, tests/test_deploy_main.sh (7i).

Lesson: a hook that is only merged is not on; check the live settings file.
