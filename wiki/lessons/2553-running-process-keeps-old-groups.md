# Lesson: usermod -aG does not reach a running user manager; check the Groups: line of its MainPID, not /etc/group (#2553)
Topics: deploy-and-services security

`id USER` reads /etc/group, so it showed the hub group, yet the account's services got Errno 13 on the hub socket. The kernel keeps the groups a process started with; `user@UID.service` and everything it starts keep the old set until it restarts. The real check is `grep Groups: /proc/PID/status` for PID = `systemctl show -p MainPID --value user@UID.service`, compared with the gid from `getent group`. install-hub.sh now does that check, restarts once, and reads it again (ADR 0192).
