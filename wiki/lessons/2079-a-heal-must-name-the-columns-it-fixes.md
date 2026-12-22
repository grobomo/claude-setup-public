# Lesson: a self-heal must name the states it repairs, not exclude the finished ones (#2079)
Topics: testing

The #1760 heal verified every card "not in Verify/Done", so it also pulled cards out of later merge-path steps (Pending approval). Allow-list the states the bug could leave (Now, Review, Queued). Add a recovery scan too, so cards a wrong move already hit end up right.
