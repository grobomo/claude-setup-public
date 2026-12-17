# Lesson: log a refusal with the name of the rule that refused, or you cannot tell which rule is wrong (#1137)

A refused auto-review used to leave one line in a `.refused` file that the next try deleted, so nobody could count causes. A row per refusal (check name, PR, head) in an append-only log, plus "was it approved by hand anyway" (the `.ok` file for that head), turns "reviews feel flaky" into a ranked list. The report only suggests; security checks (secret, URL, @) are marked keep-as-is so a count never argues for loosening them.

Check: after a week, run tools/audit-manager-role and read the refusal lines.
