# Lesson: a tool a worker needs must be named in its prompt, or it flags "not available" (#4849)
Topics: workers testing

A worker only knows what its prompt and the repo tell it. A tool named in one role file (ux-walker) is invisible to the others, so a worker flagged "no browser" while tools/check-comms-app-browser existed. Put the pointer in the shared prompt constant, and answer the repeat flag by machine once.

**Lesson:** when a flag says "X is not available", first check that the prompt names the tool for X.
