# Lesson: a cached fact from a slow remote read must cache its failure too, or every start pays the full timeout (#1484)
Topics: shell-and-scripts testing

The fleet busy line in SESSION FACTS reads worker logs over ssh (slow). It is cached 10 min in the state dir. If only a good answer were cached, an unreachable worker host would cost the 20 s timeout on every session start. So the failure ("ERR reason") is cached as well and shown as "unreadable (reason)", never as 0%.

Also: error text from coreutils (timeout, find) can hold non-ASCII quotes in some locales; a fact that copies it must force ASCII, or the "facts: ASCII only" test fails.

Check: tests 25n and 25o in modules/claude/continuous-work/tests/test_work_hooks.sh.
