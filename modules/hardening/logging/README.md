# hardening/logging

Keeps logs across reboots and records security-relevant changes.
Why and alternatives: wiki/decisions/0015-security-logging.md.

Files:
- `10-claude-setup-persistent.conf` -> /etc/systemd/journald.conf.d/
  (Storage=persistent, SystemMaxUse=1G)
- `50-claude-setup-watch.rules.in` -> /etc/audit/rules.d/ (replace
  @HOME@ with your home first)

First time (as your user, with sudo):

```
cd modules/hardening/logging
W=50-claude-setup-watch.rules
H="s|@HOME@|$HOME|"
sed "$H" $W.in > /tmp/w.rules
J=/etc/systemd/journald.conf.d
sudo mkdir -p $J
P=10-claude-setup-persistent.conf
sudo install -m 0644 $P $J/
R="systemctl restart"
sudo $R systemd-journald
sudo journalctl --flush
A=/etc/audit/rules.d
I="install -m 0640"
sudo $I /tmp/w.rules $A/$W
sudo augenrules --load
```

Check it worked: the first line shows a path under /var/log/journal, the second counts the claude rules (or use `| wc -l`: 13 rules), the third lists your sudo commands.

```
journalctl --header > /tmp/jh
grep -m1 'File path' /tmp/jh
sudo auditctl -l | grep -c claude
K="-k rootcmd -ts recent"
sudo ausearch $K -i
```

Undo: remove the two files, `sudo systemctl restart systemd-journald`,
`sudo augenrules --load`.
