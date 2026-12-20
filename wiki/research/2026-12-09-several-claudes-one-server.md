# Research: several Claudes on one server (#107)
<!-- Index: Several Claudes on one server || #107 -->

2026-12-09 18:00 CST, Claude. Web search + checks on this server.
Reddit: see Recommendation (quarantined, decision 0033). Coordination
(who takes which issue) is a separate topic:
[two-claudes](2026-12-08-two-claudes.md) (#68).

## Facts on this server (command output, 2026-12-09)
- RAM 1457 MB, swap 512 MB, 2 CPUs (`free -m`, `nproc`,
  /proc/meminfo).
- One running Claude: 426 MB RSS (`ps -C claude -o rss`).
  Peak of Claude's whole user slice: 939 MB (memory.peak).
- cgroup v2 (`stat -fc %T /sys/fs/cgroup` = cgroup2fs); the user
  manager has cpu, memory, pids delegated (cgroup.subtree_control),
  so per-user and rootless-container limits work.
- Claude already runs in its own systemd scope (systemd-run) as
  its own Unix user (decision 0024).
- podman installed (decision 0002); bubblewrap not installed
  (available in baseos).

## Options
1. **Separate Unix user per Claude + systemd limits**
   - How: one user each; limits with `systemd-run --scope -p
     MemoryHigh=... -p MemoryMax=...` or a
     user-UID.slice drop-in (systemd.resource-control(5)).
   - Isolation: file permissions + SELinux; shared kernel,
     network and packages.
   - Cost: no extra RAM. Small setup; we already do this.
   - Sources: https://www.freedesktop.org/software/systemd/man/249/systemd.resource-control.html
     https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/8/html/managing_monitoring_and_updating_the_kernel/assembly_configuring-resource-management-using-systemd_managing-monitoring-and-updating-the-kernel
2. **Rootless podman container per Claude**
   - How: image with Claude Code; project folder mounted;
     `--memory` / `--cpus`; own network namespace (can be
     default-deny like the official dev container's firewall).
   - Isolation: whole process (file tools, MCP, hooks too),
     own filesystem and network. Stronger than option 1.
   - Cost: little RAM (no second kernel); disk for images
     (base image here: 195 MB); more moving parts (image
     updates, credential mounts, hooks inside the container).
   - Official: Claude Code docs recommend a dev container for
     unattended runs: https://code.claude.com/docs/en/sandbox-environments
   - Projects found (NOT vetted, rule 6 before use):
     cc-deck https://cc-deck.github.io/docs/cc-deck/0.1/running/podman.html ,
     claude-podman https://pypi.org/project/claude-podman/
3. **Claude Code's built-in sandbox (bubblewrap)**
   - Covers the Bash tool only (file tools, MCP, hooks run on the
     host); no resource limits. A layer on top of 1 or 2, not an
     answer to "several Claudes".
   - https://code.claude.com/docs/en/sandboxing
4. **VMs (or a second VPS)**
   - Strongest isolation, own kernel. A VM inside this 1.4 GB VPS
     does not fit. A second VPS = the vps2 path in #68.

## Memory: how many fit?
- Here: about 430 MB per busy Claude, plus the rest of the
  system. Two at once fit with limits; three do not.
- Community (not verified): DreamHost measured about 210 MiB for
  an idle session and about 2 GB peak for five agents on a 4 GB VM:
  https://www.dreamhost.com/guides/paperclip/several-claude-code-agents/
  cc-deck docs say Claude Code needs 4 GB; our measurement above
  disagrees for one session.

## Recommendation
- Reddit (2026-12-09 ~22:00 CST, quarantined summary,
  community opinion): r/ClaudeAI and r/ClaudeCode searches
  found nothing on running several Claudes on one server.
  Only related point: one thread argues more parallel agents
  hit Brooks's law (coordination cost), so start with 2.
- Now: option 1 (users + MemoryHigh/MemoryMax per session). It
  costs no RAM, reuses what exists, and a limit stops one Claude
  from starving the other. Try 2 sessions, MemoryHigh=550M each.
- Later, for untrusted work (unknown repos, web content): option 2
  for that session only, after a rule-6 review of any helper.
- Option 3 as an add-on once bubblewrap is reviewed.
- Status: step A done (MemoryHigh=700M per session,
  start-claude-work.sh). Step B (claude2 user): gsu plan
  queued 2026-12-09 22:10 CST, waits for the user's yes:
  useradd claude2 (no wheel, home 700), enable-linger,
  user-UID.slice MemoryHigh=550M MemoryMax=700M
  (systemd.resource-control(5)). Checks: not in wheel,
  sudo -l says not allowed, slice limits, Linger=yes.
  Step C (later, by the user): install Claude Code as
  claude2 and log in (a secret: Claude never sees it).
