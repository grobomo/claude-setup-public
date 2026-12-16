# Lesson: search closed cards before writing a worker spec (#817)

The manager wrote #817 (earlyoom backstop) from the auto-scale plan's phase list. The worker found it already done by #661 (PR 460) and installed by a gsu run; the plan page still listed phase D as open. One worker run was spent proving a duplicate.

Check: before a spec, `gh issue list -s all -S "KEYWORD"` on the card repo and look at the live server (`rpm -q`, `systemctl is-active`); a plan's phase list is not proof that a phase is open.
