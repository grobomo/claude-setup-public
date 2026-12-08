# Projects Claude owns

Every repo Claude created or was given. Claude changes **only** repos listed here
(decision [0010](../decisions/0010-github-account.md)). GitHub repos Claude creates also
get the topic `claude-created`, so `gh repo list USER --topic claude-created` must match this list.

| Project | Where | Visibility | Purpose | Status |
|---|---|---|---|---|
| claude-setup | https://github.com/USER/claude-setup (created 2026-12-06; pushed via API until git is installed) | private | Set up Claude Code on a new server; this wiki | active |
| ssh-key-login-setup | https://github.com/USER/ssh-key-login-setup (was `ish-ssh-keys`, then `client-ssh-key-setup`; renamed 2026-12-06) | public | Client key setup + server key-only login with auto-rollback | v7 released 2026-12-07 (harden mode + keepalive doc; user OK on board card #10); v6: key login keeps the change, 3-min default; CI green: client 5 OSes, server 4 containers + Ubuntu systemd VM. Source: `modules/hardening/ssh` in claude-setup |

Other repos on the account (89 on 2026-12-06) are the user's older work: **read-only**
unless the user names one.
