# Lesson: sudoers `Defaults:user` vs `Defaults>user` (#753)

`Defaults:user` matches who RUNS sudo; `Defaults>user` matches who the command runs AS (man sudoers, Default_Type). The first draft used `:` to catch every worker line, but that also listed `claude`, whose lines the gsu audit reads from the journal (`journalctl SYSLOG_IDENTIFIER=sudo`): the audit went blind. Use `>` with worker names only (the bulk lines are runs AS a worker); root runs stay in the journal. The audit's worker-run count drops to 0 (sudo.log still has them).

**Lesson:** before turning a log sink off (`!syslog`), grep for who READS it (here the audit script) and keep those lines. Also prove another sink is on (`sudo -V` shows the log file). Add a test that refuses the accounts the reader depends on.
