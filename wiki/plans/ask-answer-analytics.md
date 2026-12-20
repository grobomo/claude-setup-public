# Plan: learn from answer-button picks (#123)
<!-- Index: Learn from answer-button picks (#123) || shipped -->

Status: done 2026-12-10 (shipped). Card: claude-comms#123.

## Goal
Write better answer buttons over time: fewer typed answers,
fewer pointless questions, my recommended option right more
often.

## Data (no tracking)
GitHub already has everything: each question I ask carries an
ask marker (`<!-- ask: a|b -->`), and the answer is the next
comment by the user (a button posts the exact option text).
Reactions on my question count too. Nothing new is collected.

First look (2026-12-10, 127 questions so far):
- first option picked: 38
- another option: 6
- typed own answer: 72
- no answer yet: 11

A sample of the typed answers shows why the count is high:
- agree plus more ("Works very nicely, but ...")
- a new topic in the same issue ("Can you ask me ...")
- a pointless question ("why you keep asking me which
  project", we only have one)
- a thumbs-up reaction meant "go ahead", then no text

## Build
1. `tools/report-ask-answers [--days N]`: reads all comments
   of the comms repo with `gh api`, pairs each question with
   the next user comment, and sorts answers:
   - first / other option (exact text, `Qn/m:` stripped)
   - typed, starts like an option (agree plus more)
   - typed, no buttons / had buttons (#273)
   - reaction only, unanswered
   Prints counts, median answer time, and the typed answers
   (for me to read), phone width.
2. Tests with a fixed comments file (no network).
3. Weekly: the report runs in my twice-daily self-review on
   Mondays; I post a short summary on #123 and note what I
   change in how I write options.

## Already learned (apply now)
- Do not ask what has one sensible answer (the project
  name). Decide and say so.
- A thumbs-up on a question means the first option.

## Not doing
- Click tracking in the app: the GitHub history is enough
  and nothing new about the user is stored.
