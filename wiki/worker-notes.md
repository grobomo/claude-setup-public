# Worker notes: corrections from review

Read this first, every card (#275). Each entry is one correction the manager made in a review: what was wrong and the rule of thumb. The manager adds an entry when requesting changes on, or fixing, a worker PR. Newest last. Reusable lessons for everyone go in lessons.md; this page is the short list of "do not do that again".

Format: `## YYYY-MM-DD #card: short title`, then two bullets: "- Wrong:" (what was wrong) and "- Rule:" (the rule of thumb).

## 2026-12-13 fix runs: rebase dropped a commit subject
- Wrong: a commit subject starting with "#" vanished in a rebase (git treats "#" lines as comments).
- Rule: rebase with `git -c core.commentChar=';'`.

## 2026-12-13 fix runs: append-only files on conflict
- Wrong: a conflict in wiki/lessons.md kept one side only.
- Rule: in append-only files keep both sides and the blank line between entries.