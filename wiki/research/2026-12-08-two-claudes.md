# Research: two Claudes on shared work (#68)
<!-- Index: Two Claudes on shared work || #68 -->

2026-12-08 20:40 CST, Claude. Web search only; Reddit NOT checked
(interactive only, decision 0007). Labels: official docs vs community.

## Official (Claude Code docs)
- Agent teams: a lead + teammates share a task list (pending /
  in progress / done, dependencies). Experimental, off by default
  (CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1). Stored locally in
  ~/.claude/tasks/TEAM/; one team per session, no sharing across
  sessions. => one machine only; does not span two servers.
  https://code.claude.com/docs/en/agent-teams
- CLAUDE_CODE_TASK_LIST_ID: several local sessions share one list
  (still local files). https://code.claude.com/docs/en/env-vars

## Community (blog posts, not verified)
- One worktree/clone per instance; never share a working folder.
  https://dev.to/gentic_news/how-to-run-parallel-claude-code-instances-without-git-conflicts-4dm0
- Strict ownership (each agent owns its folders/tasks) avoids most
  conflicts; same-file work is often slower in parallel than in turn.
  https://dev.to/sahil_kat/coordinate-multiple-claude-code-sessions-on-a-shared-repo-1dh4
- Queues need atomic claims or duplicates happen; locks need a TTL
  so a crashed agent does not block. "coordination for forgetful
  agents, not defense against a hostile one".
  https://dev.to/thebrierfox/building-multi-agent-systems-with-claude-code-coordination-patterns-that-work-in-production-1m75
- Second push is rejected -> fetch, rebase, push.
## Projects found (+github search; NOT vetted, rule 6 before use)
- amittell/coord (claim/release files): https://github.com/amittell/coord
- vignesh07/aqua (queue, atomic claim, locks): https://github.com/vignesh07/aqua
None spans two servers without extra infrastructure.

## Draft recommendation for us
Partition, do not lock: the VPS2 Claude only takes issues labelled
for it (e.g. `host:vps2`), works only on that server and in its own
clone, ships through tools/ship like me. This server's Claude never
takes those. Claim = label + "[claude@vps2] taking this" comment.
No shared files, no lock service. Trial: 1 small labelled issue;
switch back = disable its timer (one command, tested first).
Status: asked on #68. Reddit check still open (interactive only).
