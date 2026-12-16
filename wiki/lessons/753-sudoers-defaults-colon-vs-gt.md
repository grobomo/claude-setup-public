# 753: sudoers `Defaults:user` is not `Defaults>user`

`Defaults:user` matches who RUNS sudo; `Defaults>user` matches who the command runs AS (man sudoers, Default_Type). To change how a worker's sudo lines are logged, use `:`. `>` only catches runs that target that account (e.g. `sudo -u claude2`), so most lines would be missed.

**Lesson:** when a card names a syntax, check the man page for what it matches before copying it. Also: before turning one log sink off (`!syslog`), prove another is on (`sudo -V` shows the log file), or events go nowhere.
