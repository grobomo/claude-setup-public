# Lesson: a pre-push hook should not repeat a CI job that already gates the merge (#2228)
Topics: testing workers ci

The hook ran the full test map serially on the shared host, about 21 min per push, while CI ran the same map 4 jobs wide in 3 min and blocked any red merge. Keep in the hook only what is fast (lint, orphan checks) or what CI cannot run (suites needing this host, tagged `# local-only` in the map). Check: the hook prints "pre-push: N mapped suite(s) left to CI".
