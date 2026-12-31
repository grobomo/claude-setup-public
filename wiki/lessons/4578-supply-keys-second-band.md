# Lesson: sort the keys that fix the pipeline ahead of plain keys, behind user keys (#4578)
Topics: workers testing

A stable sort with a band number (0 user, 1 supply, 2 rest) keeps feed order inside each band and needs no new field. Test the band edges: supply after user, before older plain, and feed order when no supply key exists. Mutation: drop the middle band and the supply cases fail.

Check: python3 -I tests/runner/test_p0_step_supply_first.py
