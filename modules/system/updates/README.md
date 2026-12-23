# system/updates

Apply pending OS updates safely, from a phone.

`apply-system-updates.sh`:
- `status` (default): pending updates, security summary, reboot needed. Changes nothing.
- `apply`: checks disk (1 GB) and memory (400 MB RAM + swap; warns if Claude is running),
  shows the counts, asks you to type `yes`, installs everything, logs to
  `/var/log/apply-system-updates.log`, and says whether to reboot. Never reboots itself.

Parts:
- `apply-system-updates.sh`: the script above.
- `tests/`: the tests run in CI on AlmaLinux, Debian and Alpine.

Works with dnf, apt and apk. Tested in CI on AlmaLinux 10.2 (behind, so updates are really
applied), Debian 12 and Alpine 3.20.

## First-time steps

Close Claude first on small servers (updates need memory). Then:
```
cd ~/claude-setup/modules/system
cd updates
sh apply-system-updates.sh
sh apply-system-updates.sh apply
```
If it says `reboot needed: yes`:
```
sudo systemctl reboot
```

## Notes

- Reboot check: `dnf needs-restarting -r` (dnf-plugins-core). An unknown dnf command
  also exits 1, so the script first checks the plugin exists, else compares the running
  kernel with the newest installed one.
- Debian/Ubuntu: `apt-get upgrade` (never removes packages; held-back packages stay).
- Undo: package updates have no simple undo; dnf keeps history (`dnf history`).
