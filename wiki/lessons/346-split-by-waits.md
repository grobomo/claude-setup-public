# Lesson: to speed up a slow test, time each part first, then split along the waits (#346)

The sudo-window CI job took about 7.5 minutes. Per-step timings from the GitHub API (`gh api .../actions/runs/RUN/jobs`) showed all of it in one script, and the job log timestamps showed where: four real-time waits (window expiry plus audit about 145 s, NOTAFTER 65 s, step limit 64 s, gsu-ask limit 64 s). The checks themselves take seconds. Cutting the script into named parts that each start from a fresh install, and running the parts as a CI matrix axis, puts the waits side by side: wall time becomes the longest part (about 4 minutes) instead of the sum.

Gotchas:
- A part must not read a variable or file that another part made. Grep where each section variable is set and used before cutting.
- A worker token without the `workflow` scope cannot push any change under `.github/workflows/` (GitHub rejects the whole push). Split such a card: the script change in the PR, the workflow lines as a patch for someone with that scope (https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/scopes-for-oauth-apps).
- A misspelled part name silently runs nothing and "passes". Keep the names in one list and make both the selector and every block refuse a name not in it.

Check: in the run's jobs, every `sudo-window (*, PART)` job is green and the slowest one is well under the old single job time.
