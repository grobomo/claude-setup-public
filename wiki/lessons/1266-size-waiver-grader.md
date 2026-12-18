# Lesson: when a rule has an escape line, the grader must accept it too (#1266)

Topics: workers

A worker note (#1252) told workers to write "Size: one unit because REASON" for a big PR, but the grader's size check ignored it, so the rule and the machine disagreed. Whenever a note names an escape line, add it to the check in the same change and test three cases: no line, line with reason, line with empty reason.
