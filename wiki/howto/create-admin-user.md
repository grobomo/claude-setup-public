# How to: create the normal admin user (setup phase 0, card #39)
<!-- Index: Create the normal admin user || useradd, wheel, sudo check (#39) -->

Claude Code runs as a normal user, never as root. That user may use
`sudo` only when a human types the password (see
[setup plan](../plans/setup-script.md), "Not chosen: NOPASSWD").

Source: RHEL 9 "Managing sudo access" (no RHEL 10 page found;
AlmaLinux 10 behaved the same here):
https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/9/html/configuring_basic_system_settings/managing-sudo-access_configuring-basic-system-settings

## Steps (as root, e.g. the provider's web console)
Replace USER with the name you want.

    U=USER
    useradd -m "$U"
    passwd "$U"
    usermod --append -G wheel "$U"

- `--append` matters: `-G` alone REMOVES the user from every group
  not listed (RHEL docs).
- The password is for sudo only. SSH logins use keys only
  ([decision 0008](../decisions/0008-ssh-keys-only.md)).

## Check that wheel may use sudo
RHEL-family systems ship `%wheel ALL=(ALL) ALL` enabled in
/etc/sudoers; confirm it is not commented out:

    grep '^%wheel' /etc/sudoers
    visudo -c

## Check it worked (log in as USER)

    id -nG
    sudo -v

`id -nG` lists `wheel`; `sudo -v` asks for the password once and
prints nothing on success.

## Other systems
Debian/Ubuntu use the group `sudo` instead of `wheel` (from memory,
not yet checked against Debian docs; to verify when the setup
script is tested on Debian).

## On this server (checked 2026-12-07)
User (uid 1000) is in `wheel` (`id -nG`); sudo
1.9.17 (`rpm -q sudo`); /etc/sudoers is mode 0440 root (readable
only with sudo, so the %wheel line was not re-read here).
