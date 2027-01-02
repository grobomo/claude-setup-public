# Lesson: every run kind must get the manager's FLAG answer (#4716)
Topics: workers testing

Route-start has three brief builders (start, fix, wake). An input added to one (#2179) silently missed the others, and a card looped on the same FLAG. When you add an input to a brief, grep for every builder and test each one. Check: tests/test_route_flag_answer_fix_run.sh.
