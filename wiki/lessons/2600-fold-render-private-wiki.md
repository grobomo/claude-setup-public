# Lesson: a fold test pins the cadence and the exact arguments (#2600)
Topics: deploy-and-services testing

The old service ran the renderer with three arguments; the job must keep them, so the test greps the full argument list and every=2 (2 x 15 min = 30 min). Paths come from the script's own location and $HOME, never a user name.

Check: `bash tests/test_clock_job_render_private_wiki.sh`.
