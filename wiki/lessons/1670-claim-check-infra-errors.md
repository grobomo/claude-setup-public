# Lesson: a gate must not treat its own infrastructure failure as a verdict (#1670)
Topics: workers testing

After #1664 the claim check refused 6 of 7 posts, most of them "model timed out" or "not strict JSON": the model call failed, the text was never judged. Failing closed on that blocked manager replies and QA notes for hours, and with no kept output nobody could see why.

- Split the outcomes of a gate: a verdict on the content (refuse) is not an error of the machinery (unchecked). Allow the second on checks that need no model, and log it.
- Retry the cheap call once on any failure, not only on one kind; give each try its own share of the old total timeout.
- Keep the raw output of every failed try and log its path, or the next failure is again a guess.
- Count the outcomes (allow, refuse, unchecked): a rising unchecked share is the alarm for a broken model path.
- A worker clone has no model login ("Not logged in"), so a replay of real texts against the real model is impossible there; fake the model and say so.
