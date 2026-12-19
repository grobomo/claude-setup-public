# 0003 Install man pages
<!-- Index: 0003 Install man pages -->

Date: 2026-12-05. Status: accepted.

## Context

We cite man pages as sources, but this server has none:

```
$ find /usr/share/man -type f | wc -l
0
$ rpm -qd openssh-server | head -2      # what the package says it ships
/usr/share/man/man5/moduli.5.gz
/usr/share/man/man5/sshd_config.5.gz
```

So packages list their man pages, but the files were never written. The image was most
likely built with docs excluded. Nothing excludes docs now (`/etc/dnf/dnf.conf` has no
`tsflags=nodocs`; no `%_excludedocs` macro), so **new** installs get their man pages.
Packages already installed need a reinstall.

## Options

| Option | Cost |
|---|---|
| Do nothing; cite web man pages | Web versions may not match the installed version |
| Reinstall all ~330 packages | Slow; touches every package on a working server |
| **Install `man-db` + `man-pages`, reinstall only the packages we cite (chosen)** | Small, targeted |

## Decision

In the prerequisites script:

```
sudo dnf install -y man-db man-pages
sudo dnf reinstall -y openssh-server openssh-clients sudo systemd util-linux
```

Add packages to the reinstall list as we start citing them.
Verify: `man -w sshd_config` prints a path.
