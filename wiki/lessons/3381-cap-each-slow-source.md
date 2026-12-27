# Lesson: a shared deadline needs a cap per slow source, or the first slow ones starve the rest (#3381)
Topics: testing reliability

collect-planner-feeds gave every command "the time left" under one 50 s deadline. Twelve slow unit journals (5 s each) used it all, so ci and titles, which run last, failed with "no time left". A per-call cap is not enough when the call count grows: cap the whole group (UNITLOGS_S for all journals, PAIN_S for pain). In the test, assert the cut itself (a Timeout row), not only the total time: an uncapped 30 s pain pass still ended under 50 s and the first mutation was not caught.
