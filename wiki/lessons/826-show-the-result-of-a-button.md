# Lesson: a button that starts a background job must show the job's result (#826)

The Wake button returned 202 and said "Wake sent", but the router found no card and did nothing, so the user thought the button was broken. Accepted is not done: show the outcome where the user looks.

Pattern: keep the state on the server (a per-name "last tap" time and a cached result), put it in the data the page already polls, and let the page just draw it. A client-only timer is lost on every redraw (the page rebuilt the row and forgot "Wake sent"). Read the first record written after the tap; compare its time to the tap, and freeze the result so the next tick does not change it.

Check: a fake record for each outcome, one from before the tap (must be ignored), and one tick later (must not change the shown text).
