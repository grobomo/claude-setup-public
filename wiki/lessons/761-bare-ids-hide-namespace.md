# Lesson: a bare id hides which namespace it means; print the full one (#761)

**Lesson:** when a short id (#N) resolves against a default (here the board repo), every message that names it must show the resolved full form (OWNER/NAME#N). Otherwise a correct refusal about the wrong object looks like a false refusal.

- Seen 2026-12-16: a reply to PR 529 in the public repo was sent as `secretary say "#529"`. The bare #529 meant board issue 529, which had an open question, so the refusal "would hide the open question on #529" was right about the board issue but read as wrong for the PR.
- Fix: refusals and confirmations print OWNER/NAME#N; `say` with a bare #N refuses with "Did you mean OWNER/NAME#N?" when the only queue items for #N are in another watched repo.
- Check: `bash tests/test_secretary_repos.sh` (tests 8 to 8e).
