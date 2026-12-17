# Lesson: an old OWNER/NAME slug can silently reach a different repo, so check its canonical name before writing to it (#1018)

After a repo is renamed, GitHub redirects the old slug to the new one (https://docs.github.com/en/repositories/creating-and-managing-repositories/renaming-a-repository). If another repo later takes over the old name, the redirect points there instead. On 2026-12-17 the manager's send-backs for public PRs used a stale slug that now redirected to the private board repo; `gh` followed the redirect and the comments landed on unrelated board cards with the same numbers. An "issue exists" check (#910) did not help: the number existed, just in the wrong repo.

The fix asks `gh api repos/OWNER/NAME --jq .full_name` (the same REST path the relay posts to, so it follows the same redirect) and refuses when the answer differs from the slug given, case aside (GitHub names are case-insensitive).

Check: `secretary say OLD/NAME#N text` with a fake gh that maps OLD/NAME to another repo exits 2 with "refused: OLD/NAME redirects to ...; use ..." and queues nothing (tests/test_secretary_say.sh R1-R7).
