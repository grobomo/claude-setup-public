# Lesson: a fake-tool test does not prove the script works with the real tool; run it once in a throwaway container (#1129)

test_manage_firewall.sh drives manage-firewall.sh with a fake firewall-cmd, so output formats, zone defaults and the systemd-run timer were never exercised against real firewalld. A privileged AlmaLinux 10 `-init` container (systemd as PID 1, `dnf install firewalld`) lets the real script and the real tool meet without touching the host. The test SKIPs with one line when no podman/docker, no image, no systemd or no firewalld can run (this worker host has no podman, so the real run happens in CI or on a host with podman).

Check: `bash modules/hardening/firewall/tests/test_manage_firewall_container.sh` prints `ok` lines or one `SKIP` line.
