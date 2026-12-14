# Lesson: "no data" is not "all clear" (a blind alarm stays quiet)

The SSH-login alert read sshd's journal every minute. After 2026-12-09 its account could no longer read that journal: journalctl printed "No entries" and exited 0. The script took that to mean "no logins" and stayed quiet for 5 days while 50 logins happened, 4 of them from a new address.

It was found only because the weekly review flags quiet issues as STALE, and I compared the quiet with a second source (`last -i`, the login record every user can read).

Rule: every alarm needs a way to tell "nothing happened" from "I cannot see". Check access each run, or compare with a second source, and alert when the source goes dark.

Check: for each monitor, break its input on purpose (wrong permissions, empty file). It must complain, not stay silent. Fix card: #369.
