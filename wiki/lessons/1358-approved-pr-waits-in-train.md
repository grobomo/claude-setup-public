# Lesson: an alarm on "age" must skip states where waiting is the normal path (#1358)
Topics: workers

The OLD PR alert fired for approved PRs queued in the merge train, so each cost a manager reply with nothing to do. Alarm on the state that needs action (unapproved, or approved far too long), keep a longer backstop for the stuck-train case, and strip the changing hours from the alert text in the watchdog key (#1067) so the item is not re-raised hourly.
