# Set up watch group on GitHub (beat comments and the scheduled check)
<!-- Index: Set up watch group on GitHub || beat issue, one comment and token per node, github-beat config, scheduled check in the private board repo (#2831, part of #1728) -->
Topics: deploy-and-services board-and-github

Phase 4 of [watch-group.md](../plans/watch-group.md): each node edits its own beat comment on one GitHub issue, and a scheduled GitHub check alerts when the comments go stale. It works while every node is down. Why GitHub and why the private repo: decision [0208](../decisions/0208-pod-watch-github-second-watcher.md). Do the node side first: [set-up-watch-group.md](set-up-watch-group.md).

**Alert only.** The check opens an issue; it never restarts or fixes a node (0208: a fix would need a key or provider token stored on GitHub).

All steps are manager steps. Placeholders only: `OWNER/REPO` (the private board repo), `USERSERVER`, `node-a`. Parts: `modules/deadman/github-beat` (#2828) and `modules/deadman/github/` (#2829); check their headers if they changed since this page.

## Limits you must know
Source: https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows (`schedule`).
- Scheduled runs can be delayed under load, and some can be dropped. A late run is normal; set the grace well above the interval.
- The shortest interval is 5 minutes.
- In a public repo, schedules are disabled after 60 days with no activity. Use the private board repo (0208).

## 1. One beat issue
In `OWNER/REPO` open one issue, e.g. "watch group beats". Note its number. In the repo settings, Actions variables, set `BEAT_ISSUE` to that number.

## 2. One beat comment per node
On that issue add one comment per node; it must contain `<!-- beat:node-a -->` (the marker the check looks for, `check-beat-comments.py`). Post it from the account whose token the node uses (step 3): only the author can edit a comment. Note each comment id (the number after `#issuecomment-` in its link).

## 3. One token file per node
Make one fine-grained token per node: only repo `OWNER/REPO`, only permission Issues: read and write, with an expiry. One per node, so a lost node is cut off alone. Save it on that node, untracked, owner-only:

```
F=~/.config/claude-setup/gh-beat-token
umask 077
nano $F
```

Never commit it; never paste it in chat or a card.

## 4. github-beat config on each node
One line, `TOKEN_FILE OWNER/REPO COMMENT_ID` (header of `modules/deadman/github-beat`):

```
C=~/.config/claude-setup/github-beat
nano $C
```

Example, shown on two lines for width but one line in the file. Use the full path of the token file (`~` may not be expanded):

```
/home/USER/.config/claude-setup/TOK
  OWNER/REPO 123456789
```

Here `TOK` is the token file name from step 3 (`gh-beat-token`).

`GROUP_SELF` must be set (step 1 of the node how-to). Test once by hand on the node:

```
export GROUP_SELF=node-a
modules/deadman/github-beat
echo $?
```

Expect `0` and the comment edited a moment ago. No config file: exit 0 and no call. Exit 1 with "check the token": fix step 3. Then run it after `group-beat` in the beat unit (it must never block the peer beat).

## 5. The scheduled check
Copy `modules/deadman/github/group-watch.yml.template` to `.github/workflows/group-watch.yml` in `OWNER/REPO` (a commit there; worker tokens cannot push workflow files). It runs every 15 min with a 45 min grace.

## 6. Check the first run
In `OWNER/REPO`, Actions, group-watch: run it by hand (workflow_dispatch). Expect a green run and no new issue while all nodes beat.

## 7. Test: stop one node's beat
Stop the beat timer on one node (or move its github-beat config away). After the grace plus one run (up to about an hour, runs can be late), expect one alert issue for that node. Start it again: the next run comments and closes the issue. A second stale run must not open a duplicate.

## Known gap (check before step 4)
As of #2828 and #2829 (both open), `github-beat` sets the comment body to `beat NAME AT`, which drops the `<!-- beat:NAME -->` marker the check needs. Until one of them keeps the marker, step 7 alerts for every node. Check the latest code before relying on it.
