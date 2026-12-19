# Lesson: a mutation counts as caught only if the test fails for the reason you broke (#1414)
Topics: testing

tools/run-mutation mutates a temp copy of the file with no .git next to it. A tool that reads `git ls-tree HEAD` then crashes, and the run prints CAUGHT although the test never saw the mutant. Read the failing output: it must be the assertion you expected (here "top-5 hits 8 < 15"), not a traceback. For git-reading tools, mutate in a throwaway `git worktree` and commit the mutant there.
