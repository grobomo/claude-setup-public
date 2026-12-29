# Lesson: test the card's symptom, not only the step the fix takes (#4088)
Topics: deploy-and-services testing
<!-- Index: Lesson: test the symptom, not the step (#4088) -->

Card #4088 said `systemctl --user --failed` lists claude-sudo-audit-post.path. The fix put the missing .service back, and its test checked that the file was back. The .path stayed failed, because systemd keeps a failed path unit stopped "until restarted" (wiki/rca/0047-path-unit-lost-its-service.md, Follow-up).

- Pattern: make the card's own symptom the last assert (here: the unit is no longer failed).
- Gotcha: a repair that restores a file does not restore the state systemd keeps about it; reset-failed and start are separate steps.
