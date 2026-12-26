# Lesson: to drop a log line written after the fact, compare its own timestamp to the day it is about, not just its order (#3151)
Topics: pain testing

A prediction line names its day in the subject. The report keeps the first such line whose own `ts` date is on or before that day. "First wins" alone (as in score_predict) still lets in a line backfilled days later if no earlier one exists; the `ts <= day` check closes that. Test it with a fixture whose only line is dated the next day.
