# Lesson: never read FETCH_HEAD in a shared repo; fetch into a private ref (#849)

FETCH_HEAD is one file per repo, rewritten by every fetch. deploy-main ran `git fetch origin main` then `git rev-parse FETCH_HEAD`; a manual `git fetch origin pull/608/head` in the live tree landed between them, so the PR head went live (#845). Fix: `git fetch REMOTE +main:refs/deploy-main/target`, read that ref, and refuse any commit that is not an ancestor of REMOTE/main. Test it with a fake `git` earlier in PATH that runs a second fetch right after the tool's own. Gotcha: that wrapper must call the real git by absolute path in its hook, or it recurses forever.

Check: `bash tests/test_deploy_main.sh`; swap the rev-parse back to FETCH_HEAD and the "second fetch between" test fails.
