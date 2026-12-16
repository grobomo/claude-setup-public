# Lesson: when a saved value is shown in one place, list every place that shows it (#851)

#851 saved "who stopped" and showed it on the worker row, but the Stop-all bar kept its old "Paused since" text. The plan listed both; the first PR dropped the bar to stay small and did not say so, so review sent it back (PR 626, 2026-12-16).

- Grep the old text ("Paused since") before you start; each hit is a place to change or to drop on purpose.
- If you drop a plan item, say so in the PR body with the reason.
- If RAM blocks the browser check, say what you did instead (a test on the page text) and do not call the screenshot step done.

Check: `grep -rn "Paused since" modules/comms-app` shows only the old-record fallback and the screenshot test.
