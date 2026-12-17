# Lesson: test a firewall script against the real firewalld in a systemd container, not only a fake (#1129)

A fake firewall-cmd proves the script's logic, not that firewalld accepts its calls. Rootless podman runs firewalld fine with `--systemd=always --cap-add=NET_ADMIN,NET_RAW` and `/usr/sbin/init`. Gotcha: the AlmaLinux minimal image's microdnf failed with "required file not found" when exec'd directly here; running it via `/lib64/ld-linux-x86-64.so.2` worked. Build the image once (`podman build`, cached) and copy the script in per run.
