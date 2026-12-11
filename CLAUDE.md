# Project: claude-setup

## 2. Goal and environment
Goal: a repeatable, easy way (docs and/or scripts) to set up Claude Code on a brand-new server.

Reference environment (checked 2026-12-05 with `cat /etc/os-release`, `id`, `uname -r`, `claude --version`):
- AlmaLinux 10.2 "Lavender Lion", ID_LIKE="rhel centos fedora", PLATFORM_ID=platform:el10
- Kernel 6.12.0-211.53.1.el10_2.x86_64_v2
- Fresh normal user (uid 1000) in the `wheel` group. On RHEL-family systems that normally means sudo access; check /etc/sudoers before relying on it.
- Claude Code 2.1.337, installed at ~/.local/bin/claude

Where to look for sources, in this order (AlmaLinux docs and forums are sparse):
1. AlmaLinux docs: https://wiki.almalinux.org/
2. RHEL 10 docs: https://docs.redhat.com/
3. CentOS Stream / Fedora docs
4. Claude Code docs: https://code.claude.com/docs/

Note the source for every step. Turn each step that works into the setup guide/script.

## Knowledge base: wiki/
All project knowledge lives in `wiki/` (index: `wiki/README.md`). It will be published, so follow its writing rules: no secrets, IPs, hostnames, or personal details.
- Training notes (Lesson entries) go in `wiki/lessons.md`. This replaces the global rule's LESSONS.md.
- Every significant decision gets a decision record in `wiki/decisions/NNNN-short-name.md`: context, options, choice, why. Never edit an accepted record to change it; write a new one that supersedes it.
- Before building or changing any user interface, read `wiki/ux-principles.md` and add new principles there (with a test).
- Plans go in `wiki/plans/` before building. How-to guides go in `wiki/howto/`.
- Add every new page to the index in `wiki/README.md`.
- Inventory: `wiki/inventory/projects.md` (every repo Claude created or owns) and
  `wiki/inventory/dependencies.md` (every third-party component: version, source, hash, review, update policy).
  Update them in the same change that adds or alters a project or dependency.

## Track every server change
- Any change to the server (packages, /etc, services, users, dotfiles, Claude config) gets a row in `~/claude-setup-private/wiki/server-changelog.md` (private wiki) at the time it is made: when, by whom, what, evidence, and "In script?" status.
- Changes the user makes outside Claude: ask about them, and check `~/.bash_history`, `dnf history`, and `rpm -Va` for anything unlogged.
- A change is not finished until its row says `yes`, `planned` (with a link), or `no` (with a reason).
