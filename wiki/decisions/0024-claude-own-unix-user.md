# 0024: Claude gets its own Unix user, no wheel, window = plan commands only
<!-- Index: 0024 Claude gets its own Unix user; window = plan commands || (#8) -->

Date: 2026-12-07. Status: accepted (user agreed on #8: own user, after
SELinux permissive; setup script makes both accounts).

## Context
Claude runs as the admin's wheel user, so it can edit the admin's
shell files and fake `gsu` to catch the sudo password. The user asked
on #8: if Claude gets sudo, what stops it editing the admin's files?

## Options
1. Keep one user; harden ~/.bashrc (root-owned copies). Raises the
   bar only; the user owns the files Claude can write.
2. Own user, sudo window stays `ALL` for its minutes. Closes the
   shell-file gap outside windows; inside a window Claude is root.
3. Own user, not in wheel; the window rule lists only the plan's
   exact commands (sudoers Cmnd_List).

## Choice
3.

## Why
Outside a window Claude has no sudo and no write access to the admin's
home. Inside a window it can run only what the user read in the plan.
The window code already parses `$ sudo ...` plan lines for the audit,
so the list exists. Cost: a plan line must match exactly; a typo means
a new plan and window. Lines that hand out a shell are refused, or the
list would mean nothing.
Correction: the #8 reply said the window allows "only fixed scripts";
today it allows ALL. This decision makes that reply true.
