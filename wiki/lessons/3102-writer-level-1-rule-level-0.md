# Lesson: a stored "no pain" kind is written at level 1 and dropped to level 0 by its rule (#3102)
Topics: testing

The card said level 0, but tools/master-log drops a level 0 add, so the line would never be stored. predict.py writes level 1 and modules/pain/master-log-rules/pain.json gives predict.merged_prs level 0 (manager choice, see lesson 2977). Code, README, docstring and PR body must all say the same. Check: tests/pain/test_pain_predict.py asserts the writer sends `|1|` and the rule file holds level 0.
