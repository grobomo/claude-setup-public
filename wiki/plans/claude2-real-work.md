# Plan: claude2 does real work (#107)
<!-- Index: claude2 does real work (#107) || step 1: board agent done; doing + app next -->

Status: building: steps 3, 4 left (pilot and grade; steps 1-2 built). Accepted 2026-12-11 (#107, decision 0042).

## Goal
A second Claude (Linux user claude2) takes real cards from the same board, and the user can see at a glance who does what.

## Design ([decision 0042](../decisions/0042-claude2-work-tracking.md))
- Cards: one board, one issue repo (claude-comms). Each card gets an "Agent" value (claude or claude2). The user keeps living in one place; a saved board view filters by agent. No new repo.
- Code: claude2 has its own clone of claude-setup-public in its home and works on a branch `claude2/N-short-name`. It pushes the branch and opens a pull request; claude reviews it, applies the diff to its own folder and ships, then closes the pull request with the commit link. Never merge on GitHub: `tools/ship` replaces main's whole tree with claude's folder (tools/push-folder-to-github.py), so a GitHub merge would be wiped by the next ship. Only claude pushes to main, so there is one gate (tests, privacy scan, CI).
- Why not worktrees: a worktree shares one `.git` folder, and claude2 cannot read claude's home (separate Linux users by design, decision 0040). A clone gives the same isolation without opening permissions.
- Status lines: already separate (comms-app reads claude2's status dir, CLAUDE_STATUS_DIRS). The app's Now group shows the agent per card.
- Wiki edits: same rules for both agents; every change goes through the same tests (check-wiki-links, privacy scan) because both reach main only via ship. One page per pull request where possible, so two agents rarely touch the same page.

## Community view (opinion, not docs)
- Reddit: one folder + one branch per agent is the norm (usually worktrees; nobody suggested separate repos). Day-one traps: agents sharing one checkout overwrite each other, two agents grab the same port and test the wrong server, and sessions do not know what the other decided ([r/ClaudeCode](https://reddit.com/r/ClaudeCode/comments/1yfmobv/running_two_claude_code_sessions_in_parallel_with/), [r/ClaudeAI](https://reddit.com/r/ClaudeAI/comments/1x9r3fm/are_there_any_decent_tools_for_managing_multiple/)).
- Web: "one task = one branch = one worktree = one session"; branches can still conflict at merge, so review before main ([dev.to](https://dev.to/stacknotice/git-worktrees-claude-code-run-parallel-ai-agents-on-the-same-repo-2026-mga), [Better Stack](https://betterstack.com/community/guides/ai/git-worktrees-claude/)). Gains fall off past 2-4 agents ([MindStudio](https://www.mindstudio.ai/blog/parallel-agentic-development-git-worktrees/)).
- Applied here: separate clone instead of worktree (Linux users split), claude2 never runs the live comms-app port (tests use their own port), and decisions travel on the issue, which both agents read.

## Steps
1. Board: add the Agent field; `tools/doing` sets it; app shows it. Test with a mutation.
2. claude2 setup: clone, git identity "claude2", a GitHub token limited to claude-setup-public (contents + pull requests). The token is a secret: user creates it (exact clicks posted on #107), I store it for claude2 only (600). Changed 2026-12-11: the user stores it (writing in claude2's home needs root; I never run gsu); steps on #107, token typed hidden with `read -s`, gh copied to claude2's ~/.local/bin.
3. Pilot: claude2 takes one small card (#185, Stop hook loop; was #168, which I finished first) end to end: branch, tests, PR. I review and ship.
4. Grade: did it follow the rules (tests, mutation test, lessons, ASCII, cite)? Report on #107.

## Undo
Delete the clone and token; remove the field. Nothing on the server changes outside claude2's home.

## Phases
Steps 1-2 above are built, listed so the planner never files them again:

1. Board: the Agent field, `tools/doing` sets it, the app shows it (built: #107).
2. claude2 setup: clone, git identity, limited token (built: #107).

Steps 3 (pilot card) and 4 (grading report on #107) are done by the manager with claude2's own account, not worker jobs, so they are not numbered phases.
