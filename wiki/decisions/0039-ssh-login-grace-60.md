# 0039 sshd LoginGraceTime 30 -> 60
<!-- Index: 0039: sshd LoginGraceTime 30 -> 60 -->

Status: accepted 2026-12-10 CST (user on claude-comms#138:
"Raise to 60"). Supersedes the LoginGraceTime value in
[0016](0016-sshd-hardening-dropin.md); the rest of 0016 stands.
Undo: set it back to 30 in the module, apply with gsu.

## Context
The user's phone SSH app was refused (#138). The sshd journal
(gsu run 2026-12-10 21:49 CST) showed: the key was accepted,
then the app went quiet; after 30 s sshd cut the login, and
OpenSSH's PerSourcePenalties blocked the address for a while,
so retries were "refused". Likely the app waits for the user
(key unlock, biometrics, app in background) longer than 30 s.

## Options
1. Keep 30: the refusals continue.
2. 60 (chosen): double the time; still short.
3. 120: OpenSSH default.

## Choice
60. With key-only login, bots gain nothing from a longer grace
time; penalties still slow them. 60 covers a slow unlock.
Source: `man sshd_config` (LoginGraceTime, PerSourcePenalties).

## Check
After applying: `sshd -T | grep logingracetime` shows 60, and
the user's next phone login works.
