# Lesson: a check the manager repeats by hand the same way every time is a job, with one send-back before it reaches the manager (#4685)
Topics: workers board-and-github
<!-- Index: Lesson 4685: mechanical DONE ALREADY closes belong to a job || tools/recheck-refused-done -->

Source: #4685, #4347.

- Wrong: three refused DONE ALREADY flags on 2026-12-31 (and five on 2026-12-30) each waited for the manager, and each check was the same: PR merged, sha on main, path present. Closing took 2-3 tries at the claim gate.
- Why: only the manager closed a refused DONE ALREADY; the Stop hook showed the row once, so a restarted session lost it.
- Rule: when the manager does the same mechanical check three times, write the job. `tools/recheck-refused-done` pulls OWNER/REPO#N, shas and path:LINE out of the row text, checks them (PR MERGED, sha on origin/main, path:LINE exists), and verifies the card; a miss goes back to the worker once with the gate's reason, a second refusal reaches the manager. The Stop hook and session facts list every refused row older than 30 min with no answer.
- Not done here: the full RCA page (#4685 card draft) and an alarm on an unanswered DONE ALREADY.
