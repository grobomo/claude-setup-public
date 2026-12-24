# Project: claude-setup

## 2. Goal and environment
Goal: a repeatable, easy way (docs and/or scripts) to set up Claude Code on a brand-new server.

Reference environment (re-check with `cat /etc/os-release`, `id`, `claude --version`): AlmaLinux 10 (RHEL family, el10); fresh normal user in `wheel` (check /etc/sudoers before relying on sudo); Claude Code is the signed dnf package `claude-code` at /usr/bin/claude (`command -v claude`, `rpm -qf $(command -v claude)`; installed by modules/claude/install/install-claude-code.sh). The ~/.local/bin copy of the native installer is not used here.

Sources, in order: wiki.almalinux.org, docs.redhat.com (RHEL 10), CentOS Stream / Fedora docs, code.claude.com/docs. Turn each step that works into the setup guide/script.

## Knowledge base: wiki/
All project knowledge lives in `wiki/` (index: `wiki/README.md`). It will be published, so follow its writing rules: no secrets, IPs, hostnames, or personal details.
- Training notes (Lesson entries) go in `wiki/lessons/` (one file per lesson, see its README; older ones are in `wiki/lessons.md`). This replaces the global rule's LESSONS.md.
- Every significant decision gets a decision record in `wiki/decisions/NNNN-short-name.md`: context, options, choice, why. Never edit an accepted record to change it; write a new one that supersedes it.
- Before building or changing any user interface, read `wiki/ux-principles.md` and add new principles there (with a test).
- Plans go in `wiki/plans/` before building. How-to guides go in `wiki/howto/`.
- Add every new page to the index: put one line near its top, `<!-- Index: TITLE || NOTE -->` (NOTE optional). Do not edit wiki/README.md for it.
- Inventory: `wiki/inventory/projects.md` (repos) and `wiki/inventory/dependencies.md` (third-party parts: version, source, hash, review, update policy). Update in the same change.

## Track every server change
- Any change to the server (packages, /etc, services, users, dotfiles, Claude config) gets a row in `~/claude-setup-private/wiki/server-changelog.md` (private wiki) when made: when, by whom, what, evidence, "In script?".
- Check `~/.bash_history`, `dnf history`, `rpm -Va` for unlogged user changes.
- A row is done only when "In script?" says `yes`, `planned` (link) or `no` (reason).
