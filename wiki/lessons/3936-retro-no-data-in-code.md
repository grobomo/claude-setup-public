# Lesson: decide "no data" in code, so the model is never asked to guess (#3936)
Topics: testing general

A retro question whose input file says "no data" is answered in code and left out of the model prompt. A model asked an empty question tends to fill it in. Test it by removing the inputs: the fake model must not be called.
Keep a new model call inside the stage's existing cost cap by lowering the first call's cap (0.6 + 0.4 = 1), because tools/report-reflection-cost reads one Sonnet number per day.
