# 0362: the firm restart limit follows the compact window
<!-- Index: 0362: firm restart limit = 60% of compact window || part-supersedes 0036 (#5383) -->
Topics: workers testing

Status: accepted 2027-01-02 (worker, card #5383). Easy to undo: revert the PR. Part-supersedes 0036: the window stays 120000 until measured.

## Context
0036 set the window to 120k; the firm restart ask stayed at a fixed 150k and never fired (RCA 0262).

## Options
- A: one fixed lower number (72000). Drifts again when the window changes.
- B: a share of the window (chosen). One knob.
- C: force a restart from a PreCompact hook. A hook cannot restart the session by itself; needs research first.

## Choice
B, 60%. A session compacted at about 84k with a 120k window (card #5383), so 60% (72k) asks before that point. Changing the window itself needs before/after numbers from live sessions; the card keeps that open. Reddit (community opinion, not docs; r/ClaudeAI via broker, #3032): no thread was about CLAUDE_CODE_AUTO_COMPACT_WINDOW, so the window value stays open. Adjacent points agree with a restart before compaction: an agent cannot recall its reasoning after a compact, and commenters keep a file of decisions, the last observed value and ruled-out fixes, then reread it (https://reddit.com/r/ClaudeAI/comments/1yzqq8p/no_your_agent_doesnt_know_why_it_did_that/). One thread (19) asks if anyone sets compaction below the 1M window; its comments were not read.

## Who applies
The window value in settings.json is applied by the manager with set-claude-token-saving-env.sh (COMPACT_WINDOW); no change to it here.
