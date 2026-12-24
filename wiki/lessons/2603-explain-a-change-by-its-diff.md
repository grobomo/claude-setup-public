# Lesson: to explain a file change, compare to a start copy, not just a command name (#2603)
Topics: security testing

A word list ("groupadd ran") cannot say what was added. The audit now copies /etc/group and /etc/gshadow at grant start and explains a sysusers change only if every added line is a declared group and nothing was removed.

**Lesson:** keep the check POSIX sh (the script is `#!/bin/sh`: no `<(...)`), and test a rule with a case that fails only that rule, or a mutation survives (my first removal test failed for another reason).
