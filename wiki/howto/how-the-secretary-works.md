# How the GitHub "secretary" works
<!-- Index: How the GitHub secretary works || #73 -->

How your GitHub messages reach the manager, and how replies get back.
Code: tools/secretary. Design: [plans/github-secretary.md](../plans/github-secretary.md).
Asked on claude-comms#73.

## The flow
```
you comment on GitHub
  |  secretary.timer, every 2 min
  v  (no AI: plain script)
collect: new issues + comments
  -> local queue (SQLite, private)
  |
  |  manager working: the Stop hook
  |  hands over items between tasks
  |  manager idle: claude-wake.timer
  |  (every 2 min, no AI) types
  v  "run tools/secretary next"
next: the manager gets ONE item
  ... works, replies:
done N "reply" -> outbox
  |  secretary.timer: relay
  v
[claude] comment on GitHub
```

## Rules
- Only the repo OWNER's text is queued. Bots, other people and
  Claude's own `[claude]` comments are skipped (public repos: anyone
  can comment; their text never reaches the manager).
- One item at a time, highest priority first (labels P0..P4,
  unlabelled = P2), then oldest.
- Same issue, several comments in a row: since 2026-12-08 (#73)
  `next` merges all waiting comments on that issue into ONE item,
  so the manager reads them all and answers once.
- A pure worker status note (ends with `<!-- worker-note -->`; no question, FLAG, ask marker or send-back) is closed at collect with note "status note: auto-closed (#3940)", so it costs no manager turn. `secretary status-digest` lists the last 24 h of them.
- `say` refuses a new ask while `SECRETARY_MAX_OPEN_ASKS` (15) asks are open. It counts from the local queue first and checks GitHub only at the cap, with at most `SECRETARY_ASK_GH_CALLS` (40) gh calls; an unchecked ask counts as open (#3846). The refusal names `say --decided #N TEXT` and `say --withdraw #N TEXT` as ways to answer an open ask (#4610).
- `say #N` refuses (exit 2, nothing queued) a reply while a chat item tagged new ("chat (new issue?): ") is in play, unless the user's own words in it name #N: open the new card with `tools/board add` and reply there. `--item ID` checks only that item; without it every given new-tagged chat is checked; a say with `--as` is not checked (#4148, RCA 0065).
- An item stays "given" until the manager closes it: `done N "reply"`
  (posts the reply) or `defer N "why"`.
- `done` and `defer` refuse (exit 2, nothing written) a note that names a dl- key which is not dl- plus 8 hex digits or which delegate.jsonl does not hold (#4629, RCA 0151), or a free key with no card in the rest band of the p0_step order (not a user or supply key), which may never run; add `wait-ok: REASON` to allow it (dl-5c007d7b, #4641, RCA 0156).
- The hand-off line names the item's card only when it is an open manager card; else it names `SECRETARY_CARD` (env, else `SECRETARY_CARD=` in board.env; unset: card 700), e.g. "#S worker flag #N: TITLE" or "#S reply on #N". `status` ends with ", hand card #S closed" (or "not manager") when that card is wrong (#4708, RCA 0066).
- GitHub is the source of truth: if replies cannot be posted for
  over 10 min, `next` refuses until GitHub works again.
- Reminders: `secretary remind #N WHEN "text"` queues an item at
  that time (and notes it on the issue).
- Every 6 h a local "deep review" item: unanswered or stale issues,
  board drift (tools/github-review-report, tools/board lint).
- Triage label `worker-ok` (#239): add it only when the card needs no sudo, no secrets, no publishing and no decision by the user, and fits one PR of about 300 lines. Default: no label. Only labelled cards go to worker Claudes (tools/route-cards-to-workers).

## Delays you can expect
- Collect: up to 2 min after your comment.
- manager idle: woken after an item waited 5 min (+ up to 2 min).
- manager working: at the end of the current step.
- Your reply on GitHub: up to 2 min after the manager closes the item.

## Where things live
- Queue: ~/.local/state/claude-setup/secretary.db (mode 600).
- Timers: modules/claude/continuous-work/ (secretary, claude-wake,
  github-review), installed by install-continuous-work.sh.

## Redact a word in our own comment (#2812)
`secretary redact COMMENT_ID OLD NEW [--repo OWNER/NAME]` replaces OLD with NEW in one of our own comments. It refuses (and sends nothing) unless the body starts with an `[L4 ...]` tag and OLD occurs in it. The tag and a last `<!-- ... -->` marker line are never changed. Each redaction adds one line to `redact.log` in the secretary state directory: time, repo, comment id, and the sha256 of the old and new body (never the text).
