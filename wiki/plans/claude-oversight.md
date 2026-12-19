# Plan: keeping tabs on worker Claudes long term (#107)
<!-- Index: Oversight of worker Claudes (#107) || gate, rule check, 1-in-20 redo, exam; span 3-4 -->

Status: done 2026-12-13 (steps 1-6 built; the 20-card span check is an ongoing measurement). Follows [claude2-real-work.md](claude2-real-work.md) (pilots 1 and 2 done).

## Goal
claude2 (and later more workers) take real cards. I can show, with numbers, that each worker meets the rules we built together, without redoing every card. The same checks tell us when one manager is not enough.

## Design: four layers, cheapest first

1. Gate (every card, exists today). Workers never push to main. Every change goes PR -> my review -> `tools/ship` (tests, privacy scan, CI). A bad change can cost review time, never a broken main.
2. Rule check (every card, automatic, new). A script `grade-worker-pr` reads the PR and scores the rules a machine can check: tests touched, a break-on-purpose step mentioned, ASCII only, 38-column code blocks, lesson or decision record when the card needs one, changelog row for server changes, sources cited, and a diff-size flag. Output: a short score line posted on the PR. Cheap, so it runs on all cards.
3. Shadow redo (1 card in 20, random). Before I open the worker's PR, a seeded random draw picks the card; I do it blind in a scratch copy, then compare: bugs one of us missed, test coverage, time and limit %. The seed and draw are logged so the choice cannot be bent afterwards. 1 in 20 is the user's number; at about 3 worker cards a day that is one redo a week.
4. Exam (benchmark). About 5 past cards with known good answers and hidden tests the worker cannot see (kept in my home). Every new worker, and every worker after a model or rules change, takes the exam before real cards. Re-run monthly to catch drift.

## Signals per worker (weekly line on #107)
- Cards done; review rejects (PR needed changes); rule-check score.
- Escapes: bugs found after ship (card reopened, user Verify failed). This is the number that matters most; the other layers exist to keep it near zero.
- Shadow-redo result; exam score.
- Turns, minutes, limit % per card (no $).

## Every worker knows how to work
- Same rules: the worker's `~/.claude/CLAUDE.md` is a copy of mine, checked by a test (a hash compare) so they cannot drift apart. Project rules come with the clone.
- Same lessons: the worker reads `wiki/lessons.md` from its clone; my review notes become lessons, so every worker learns from each mistake once.

## How many workers can one manager handle? (prediction, to test)
- The limit is not attention; it is my review time and the shared usage limit (both Claudes use one account, #72).
- Prediction: review costs about a quarter of the worker's effort per card. Then 3 to 4 workers fill my time before I do any cards myself. Above that, add a second manager or trust layer 2 more (skip human-style review for low-risk cards, as the AWS gated pipeline does).
- Human span of control for comparison: 3-5 reports for player-coaches, 15+ for routine work ([McKinsey](https://www.mckinsey.com/capabilities/people-and-organizational-performance/our-insights/how-to-identify-the-right-spans-of-control-for-your-organization), [Gallup](https://www.gallup.com/workplace/700718/span-control-optimal-team-size-managers.aspx)). I am a player-coach, so 3-5 fits.
- Test: log my review minutes and limit % per worker card for the next 20 cards. If review is above a third of the worker's effort, the prediction is too high; I post the real number on #107.

## Community view (opinion, not docs)
- Web: "supervise by exception": write down in advance which signals reach a human, sample the rest ([Augment Code](https://www.augmentcode.com/guides/human-in-the-loop-vs-human-on-the-loop)). Agents say "done" when the model stops, not when checks pass, so a gate outside the agent is the norm ([dev.to](https://dev.to/battyterm/how-to-supervise-ai-coding-agents-without-losing-your-mind-53m4)). Review depth by risk tier ([AWS](https://aws.amazon.com/blogs/devops/building-a-gated-review-pipeline-for-ai-coding-agents-on-aws/)).
- GitHub: swarm-orchestrator gates merges on automated checks ([dev.to](https://dev.to/moonrunnerkc/how-i-built-a-verification-layer-for-copilot-clis-multi-agent-output-4b7h)); Addy Osmani's [Code Agent Orchestra](https://addyosmani.com/blog/code-agent-orchestra/). Not adopted: they assume one Unix user and merging on GitHub; ours splits users and ships from my folder (decision 0042). Ideas taken: automatic gate, verdict per PR.
- Reddit: check what the agent cannot narrate around: run the tests yourself in a clean checkout, look at `git diff --stat` (a "small fix" touching 30 files is a flag); PR review is the bottleneck; every escaped bug gets a new test; 3-4 coordinated sessions at once is a common ceiling; nobody had a way to check the checker ([verify thread](https://reddit.com/r/ClaudeAI/comments/1udrmrb/if_you_run_coding_agents_unattended_or_in/), [orchestrate thread](https://reddit.com/r/ClaudeAI/comments/1w989ol/how_do_you_actually_orchestrate_your_ai_agents/)). Applied: ship already re-runs tests from my folder; the rule check adds a diff-size flag; escapes become tests; the shadow redo is how the checker gets checked.

## Steps
1. Keep assigning cards to claude2 now (layer 1 is enough to start).
2. Rules sync test (CLAUDE.md hash compare). Done: `tools/sync-worker-rules` (same rules, 2026-12-12).
3. `grade-worker-pr` + tests (break it on purpose: a PR with a non-ASCII line must score lower).  Done 2026-12-12 (#239): `tools/grade-worker-pr N`; claude2 PRs #4-#7 all score 7/7; 4 mutants caught by `tests/test_grade_worker_pr.sh`.
4. Shadow-redo draw (seeded, logged) + compare template. Done 2026-12-12: `tools/draw-shadow-redo N` (exit 0 = redo). Same card, same answer; the seed stays private (mode 600) and only its hash is logged. Tests: `tests/test_draw_shadow_redo.sh` (mutants: seed in log, always-redo). Compare template, one comment on the card:

```
Shadow redo #N
Bugs only claude2 missed:
Bugs only I missed:
Tests: claude2 N / me N
Time: claude2 N min / me N min
Limit %: claude2 N / me N
Verdict:
```
5. Exam. Built 2026-12-12: `tools/run-worker-exam NAME` (tests: `tests/test_run_worker_exam.sh`, 10 checks; mutants: no test overlay, no new-file capture, no worktree cleanup, no folder for a new test). Items live in my home (`~/.local/share/claude-setup/worker-exam/items/`, mode 700), each a past card: base commit, fix commit, brief, hidden test files. The worker gets only the brief and a depth-1 copy of `base` (no remote, so the fix is not in its history); its diff comes back, the fix commit's tests go on top, and they decide. `--check NAME` proves an item discriminates (base fails, fix passes). 5 items: #186, #207, #212, #231 (find-the-cause) and #247 (follow a written interface, since its tests check exact names). Known limit: the worker can still browse the public repo on GitHub; its transcript (`~/exam/*.json` in its home) is kept to check. Results: `results/results.tsv` (pass, seconds, test line).
6. Weekly signals line on #107; after 20 cards, compare the span prediction with the numbers. Tool: `tools/report-worker-signals [DAYS]` (v1: exam pass rate and minutes; card signals n/a until #239). Built 2026-12-13: posts every Sunday from daily-reflection.service when `SIGNALS_ISSUE` is set; first line posted by hand.

## Undo
All of it is scripts and wiki pages in this repo; delete them. Nothing outside claude2's home changes.
