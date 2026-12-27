# Research: one account for many claude -p runs, or one per slot (#3385, #3412)
<!-- Index: One account or many for parallel claude -p runs || recommendation + draft decision (#3385) -->

Question: should parallel `claude -p` runs share one login, or get one per slot or project? And how do parallel runs share lessons; does per-run auto memory lose learning?

## Summary

Keep one account per role (manager, worker pool), not one per run. Separate config dirs only where a token race is seen. Share lessons through git (wiki/lessons, worker-notes), never through auto memory. A per-run auto memory dir loses nothing that git does not already carry.
Sources: https://code.claude.com/docs/en/authentication, https://code.claude.com/docs/en/memory, wiki/howto/claude-p-memory-scope-spike.md, wiki/lessons/README.md

## Findings

1. One config dir holds one login. Each `CLAUDE_CONFIG_DIR` has its own settings, history and login, so a dir per account is the documented way to run several accounts.
Sources: https://code.claude.com/docs/en/authentication (section "Log in with multiple accounts")

2. Credentials live in `.credentials.json` under the config dir on Linux. Every run that shares the dir shares the file and its refresh token.
Sources: https://code.claude.com/docs/en/authentication (section "Credential management")

3. For unattended runs the docs offer a one-year token from `claude setup-token`, set as `CLAUDE_CODE_OAUTH_TOKEN`. It is read from the environment, so many runs can use one token without writing the credentials file. It needs a paid plan.
Sources: https://code.claude.com/docs/en/authentication (section "Generate a long-lived token")

4. A stored login ends on a date; `claude auth status --text` shows it and using Claude Code does not extend it. This is the cost of one login per slot: more logins to renew.
Sources: https://code.claude.com/docs/en/authentication (section "Check when a stored login ends")

5. Auto memory is per git repository: all worktrees and subdirectories of one repo share one memory dir. `autoMemoryDirectory` (any settings scope, including `--settings`) moves it.
Sources: https://code.claude.com/docs/en/memory (section "Auto memory")

6. Only the first 200 lines or 25KB of MEMORY.md load at session start, so auto memory is a small, lossy store, not a shared knowledge base.
Sources: https://code.claude.com/docs/en/memory (section "CLAUDE.md vs auto memory")

7. CLAUDE.md and committed `.claude/settings.json` reach everyone who clones the repo; `.claude/settings.local.json` and user settings do not.
Sources: https://code.claude.com/docs/en/settings (section "Settings files and who they affect")

8. Measured here: with the `autoMemoryDirectory` key a run does not see another run's note; env vars alone do not separate memory.
Sources: wiki/howto/claude-p-memory-scope-spike.md

## Community opinion (not official docs)

- Many concurrent sessions on one login race on the single-use refresh token; reporters saw forced re-login.
Sources (community opinion, not official docs): anthropics/claude-code#43392 (closed as duplicate 2026-05-08; a comment says a cross-process lock on credential writes was added in v2.1.136), anthropics/claude-code#54443 (HTTP 400 on refresh, closed not planned 2026-08-15)
- Separate config dirs did not isolate the macOS Keychain entry. This server is Linux, where the file under the config dir is used (finding 2), so it does not apply here.
Sources (community opinion, not official docs): anthropics/claude-code#70697 (closed as duplicate 2026-06-28)
- Reddit (asked via broker, summaries read): r/ClaudeAI on running `claude -p` unattended in containers and token exposure to a hijacked run found no threads, so no claim rests on it. r/podman on rootless memory limits and egress allowlists had no comment on either (the summary calls this a gap in the source); only author claims and listing snippets came back, none checked by a commenter, so nothing from Reddit is used as evidence.

## Third option: one rootless podman container per claude -p run (#3412)

Option 3b in this page: keep one login per role (option 3 of decision 0235) and also run each `claude -p` in its own rootless podman container. It changes isolation, not the number of logins.

### Comparison

| Aspect | One account per slot | One account per project | One container per run (login per role) |
|---|---|---|---|
| `~/.claude` isolation | Own `CLAUDE_CONFIG_DIR` per slot; runs in one slot still share it | Own dir per project; parallel runs in a project share it | Fresh or copied-in dir per run, gone with the container (`--rm`) |
| Token exposure to a hijacked run | Its slot's credentials file is readable by the run | Same, for the project's file | Run sees only what is mounted or passed; a token in the environment is still readable by the run. Docs advise keeping credentials out of the boundary (a proxy that adds them) |
| Per-run memory cap | None from Claude Code; needs systemd or cgroup setup outside | Same | `podman run --memory`; needs cgroup v2 with `memory` delegated to the user |
| Egress allowlist | None by itself | None by itself | Only coarse by itself (`--network none`, internal network); a per-domain list needs a proxy or firewall rules |
| RAM and disk cost | One login, no extra | One login, no extra | Extra: image on disk, container start per run, runtime overhead (measured below) |
| Image upkeep | None | None | Rebuild and re-pin the image when Claude Code or the base changes (see dependency rules) |
| How lessons reach each run | Through git (clone) | Through git | Through git: the clone is mounted or made inside; nothing else is needed |

Sources for the rows: https://code.claude.com/docs/en/authentication (config dir per account, credentials file), https://code.claude.com/docs/en/sandbox-environments (a container or VM is the recommended boundary for unattended runs; run as non-root), https://code.claude.com/docs/en/agent-sdk/secure-deployment (credentials, network and resource limits for a deployment), https://docs.docker.com/ai/sandboxes/agents/claude-code/ (login without exposing the token inside), https://developers.cloudflare.com/sandbox/coding-agents/claude-code/ (credential added outside the sandbox), wiki/lessons/README.md. The "login per role" column rests on findings 1 to 4 above.

Rows with a limit from the search results (opened only as search snippets, not read in full): memory and CPU caps in rootless mode need cgroup v2 with the controllers delegated to the user (https://access.redhat.com/node/6127051, https://discussion.fedoraproject.org/t/io-resource-limits-not-supported-in-rootless-containers/80669); on cgroup v1 the limit is silently ignored (GitLab runner docs MR 6936 on gitlab.com). This host has cgroup v2 and its user slice lists `cpu memory pids` (checked here: `cat /sys/fs/cgroup/user.slice/user-1004.slice/cgroup.controllers`), so a memory cap would be available once podman exists.

### Measure: container vs bare (kept output)

Container: not measured. The worker account cannot start one, because podman is not installed and the worker has no sudo:

    $ podman --version
    podman: command not found
    $ rpm -q podman
    package podman is not installed

The account does have a subuid range (`claude5:786432:65536` in /etc/subuid), so rootless would only need the package (a manager step: sudo dnf install podman).

Bare, one short run (`claude -p "say ok" --max-turns 1`, peak RSS of the child via Python `resource.getrusage(RUSAGE_CHILDREN)`): 227100 kB (about 222 MB). That run stopped with "Not logged in - Please run /login" (exit 1), so it is the start-up cost only, not a full model turn. For comparison `claude --version` alone peaked at 23712 kB. The host has 955 MB RAM and 437 MB free disk (98% used): about two bare runs plus a container runtime would not fit comfortably, and an image of a few hundred MB may not fit the disk at all. Not proven: a container run's RSS and the image size.

### Community opinion (not official docs)

Labelled as opinion; none of these pages was opened in full, only their search snippets were read (a standard web search, mode "standard").
- Podman as a sandbox for untrusted code: rootless gives user namespaces and no privileged daemon, so an escape does not give host root; `--memory` is a hard cap with OOM kill. Source (community opinion, vendor blog): https://oneuptime.com/blog/post/2026-03-18-use-podman-sandbox-untrusted-code/view
- Sandboxing Claude Code in CI: use a short-lived token for repo access and avoid login flows in CI. Source (community opinion): https://dev.to/claude_code_security/claude-code-in-cicd-sandboxing-strategies-that-actually-contain-the-blast-radius-150j
- A coding-agent sandbox write-up where the sandbox only sees a placeholder token, resolved outside it. Source (community opinion): https://dev.classmethod.jp/en/articles/reona-openshell-claude-code-codex/
- Shared bind mounts under SELinux can need relabelling in per-job containers (a GitLab runner case). Source (community opinion): https://developers.redhat.com/index.php/articles/2026/05/26/solutions-selinux-mcs-challenges-gitlab-runners
- Stack Overflow and Server Fault: the searches returned no thread from either site for this topic, so no claim rests on them. Reddit: read, no usable thread (above).
- GitHub and web: anthropics/claude-code issues cited in the section above (#43392, #54443) are the only repo threads used; the topic search found no issue on token exposure in per-run containers.

### What this changes

Containers add a per-run memory cap, a clean `~/.claude` and a boundary a hijacked run must cross. They do not add an egress allowlist (needs a proxy), and do not remove the token from the run if the token is passed in its environment. On this host they are blocked by a missing package and by 437 MB of free disk. They are also the costly option on 955 MB of RAM.

## How parallel runs share lessons

Through the repo, not through memory: a run writes a Lesson file (wiki/lessons/), reviewers add wiki/worker-notes.md entries, and every run reads those first. They arrive by merge, so they are reviewed, versioned and visible to the user. Auto memory is private to one dir and capped at 200 lines.
Sources: wiki/lessons/README.md, wiki/worker-notes.md, https://code.claude.com/docs/en/memory (section "Auto memory")

## Does per-run auto memory lose learning?

Not for lessons that matter, because those are written to git. What it loses is small habits a run noted for itself. Per-run dirs also stop a bad note from one run steering the next ones, and the spike shows `autoMemoryDirectory` isolates reliably. If a note is worth keeping, the run writes it as a Lesson.
Sources: wiki/howto/claude-p-memory-scope-spike.md, https://code.claude.com/docs/en/memory (section "CLAUDE.md vs auto memory")

## Recommendation

1. Logins: one per role. A token for the whole pool via `CLAUDE_CODE_OAUTH_TOKEN` (finding 3) avoids credential-file writes and so the refresh race.
2. Split a login (own `CLAUDE_CONFIG_DIR`) only when re-login failures appear in the logs with many runs at once.
3. Memory: per-run `autoMemoryDirectory`; lessons through git.
4. Containers per run are a later hardening step, not part of this choice (see the section above).
5. Do not create an account per project: it adds renewals (finding 4) and shares nothing useful.
Sources: https://code.claude.com/docs/en/authentication (sections "Generate a long-lived token", "Check when a stored login ends"), https://code.claude.com/docs/en/memory, anthropics/claude-code#43392

Not proven: how many concurrent runs one subscription login handles before rate limits; no number is measured here. Draft decision: [decision 0235](../decisions/0235-one-account-many-claude-runs.md).
