# Lesson: test that a how-to covers every plan step by parsing the plan, not by hand-listing steps (#1979)
Topics: board-and-github workers

The test reads the numbered steps from the plan and looks up the matching how-to section, so a new plan step with no how-to section fails. Mutate by renaming one `Undo` line in a temp copy (`tools/run-mutation`); a whitespace-only mutation is correctly NOT caught, so pick a real one.
