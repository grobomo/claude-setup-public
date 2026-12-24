# firewall-read

Read-only firewall rule list for the web push inbound check (#2797, part of #1728).

- `read-firewall-rules.sh` -- prints `firewall-cmd --list-all`, `firewall-cmd --direct --get-all-rules` and `nft list ruleset` as three labeled sections. Needs root; the approval queue installs it as `/usr/local/sbin/claude-read-firewall-rules` and runs it (`wiki/queue/2797.steps`). Changes nothing.

First-time steps: none by hand. The manager runs the steps file through gsu (`wiki/howto/approval-queue-gsu.md`). Test: `bash tests/test_read_firewall_rules.sh`.
