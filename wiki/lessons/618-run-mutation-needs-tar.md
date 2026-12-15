# Lesson: tools/run-mutation fails on a box without tar; mutate a temp copy by hand (#618)

On this server `tools/run-mutation` died with "tar: command not found" and "copy failed", so no mutation ran and nothing was proven. Do not skip the mutation: copy only the tool and its test into `mktemp -d` (keep the `tools/` and `tests/` layout, the test finds the tool from its own path), change one thing there with a small `python3 -I` replace that asserts the old text exists, run the test, delete the copy. The real tree is never touched.

Also: a mutation can survive because a second check catches the same fault. Dropping the upload exit-code check survived in #618 because the "no link in the reply" check also exits 1. That is an equivalent mutant, not a test gap; say so.

Check: `command -v tar` before relying on run-mutation.
