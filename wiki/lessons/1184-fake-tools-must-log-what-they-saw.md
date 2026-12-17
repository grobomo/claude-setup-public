# Lesson: a fake tool in a safety test must record what it SAW, not only what it was called with (#1184)

The review agent must never see a symlink, a `.git` file or a hostile `CLAUDE.md`. A first test only checked that the checkout was removed afterwards; the mutation "do not delete symlinks" survived. The fake `claude` now looks inside its `--add-dir` at run time and logs `LINKS=`, `GITFILE=` and `FILES=` (cwd must be empty), and the test greps those. Likewise a test that greps `--tools Read,Grep,Glob` passes for `Read,Grep,Glob,Bash`; anchor on the next flag.

Also: fakes that count calls with `wc -l` of a log break when an argument has newlines (a system prompt, a multi-line body). Use a separate counter file.

Check: `tools/run-mutation --file MUTANTS -- bash modules/review-agent/tests/test_brief_manager_pr.sh` reports "caught 7, missed 0".
