# Lesson: a check run on a page that failed to load files one card per symptom; stop at the cause (#942)

When a precondition fails (board did not load), skip the checks that depend on it and fold event noise (page errors) into the one card. Gotcha: tests that need a browser skip on workers, so also pin the branch with a source-level test and mutate it.
