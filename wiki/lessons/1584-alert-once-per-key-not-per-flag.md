# Lesson: dedupe an alert by what it is about (PR + head), not by a flag that other code resets (#1584)
Topics: workers testing

The router's fix-cap alert was guarded by `fixes.noted`. A different path (`clear_noted`, #684) resets that flag whenever the PR looks clean, so a PR that flipped clean -> red on the same commit alerted again (two identical secretary items for PR 1160).

Rule: when a flag serves two jobs (here: "STUCK alarm on" and "alert already sent"), split them. Store the key the alert is about (`fixes.cap_head`) and send only when the key changes. Also check "is there anything to do?" (a Manager OK on the head) before alerting at all.

Test pattern: drive the flip (bad -> good -> bad on one key) and a key change, and count the alerts: 1, then 1 more.
