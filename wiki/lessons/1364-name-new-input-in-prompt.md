# Lesson: a new input to an LLM job must be named in its prompt too, or the model never reads it (#1364)

The daily reflection wrote several evidence files, but the model only looks at the ones the PATTERNS prompt lists. Adding `idle-causes.txt` meant two edits: the `gather()` step that writes it, and the file list in the prompt. A test can check the first; check the second by grepping the prompt for the file name.

Topics: testing workers
