# Lesson: 440 - a bare code fence is not always a command

A plain ``` fence holds commands, but also reports, tables and diagrams. A filter that blocks "commands the user must run" and treats every bare-fence line as a command blocks normal replies too ("Asks: 415"). Rule used: a shell-tagged fence always counts; in a bare fence, a line counts only when its first word is a builtin or on PATH.

Gotcha: test the false-positive side too. The first version had only "refuse cd/git" tests, so a merge bot passed it. Add a "report block passes" test next to every "command block refused" test.
