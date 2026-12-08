# hardening/logging

Keeps logs across reboots and records security-relevant changes.
Why and alternatives: wiki/decisions/0015-security-logging.md.

Files:
- `10-claude-setup-persistent.conf` -> /etc/systemd/journald.conf.d/
  (Storage=persistent, SystemMaxUse=1G)
- `50-claude-setup-watch.rules.in` -> /etc/audit/rules.d/ (replace
  @HOME@ with your home first)

First time (as your user, with sudo):
    L=modules/hardening/logging
    sed "s|@HOME@|$HOME|" $L/50-claude-setup-watch.rules.in > /tmp/w.rules
    sudo mkdir -p /etc/systemd/journald.conf.d
    sudo install -m 0644 $L/10-claude-setup-persistent.conf /etc/systemd/journald.conf.d/
    sudo systemctl restart systemd-journald
    sudo journalctl --flush
    sudo install -m 0640 /tmp/w.rules /etc/audit/rules.d/50-claude-setup-watch.rules
    sudo augenrules --load

Check it worked:
    journalctl --header | grep 'File path' | head -1   (-> /var/log/journal)
    sudo auditctl -l | grep -c claude                   (or: | wc -l, 13 rules)
    sudo ausearch -k rootcmd -ts recent -i              (your sudo commands)

Undo: remove the two files, `sudo systemctl restart systemd-journald`,
`sudo augenrules --load`.
