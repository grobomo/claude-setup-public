# Lesson: an exemption that reads an extra source must hold the alert when that read fails, or a slow read turns into a false alert (#1728)
Topics: planner testing

The #3979 rule keeps a key held by an open PR out of the "dropped" alert by grepping the journal for the router's overlap line. On a loaded host the read failed, the rule fell back to the old rule, and 2 held keys were alerted (RCA 0054). When the exemption's data is missing, keep the last state and alert on the missing source instead. Test the failed and the slow read, not only the found and not-found cases. A fact one tool hands to another belongs in a state file, not a log line.
