# Lesson: a "Manager: OK" comment is not a review, so say so once (#690)

PRs 442 and 443 were green and OK'd by comment. The router's gates read formal reviews and the auto-review file, so it never merged them and two workers waited 45 min. The guard hook (#578) also counts only a PR review on the head commit. A silent "nothing happens" state needs an alert, once per head commit (state file key `ok:N`), not on every sweep.

Check: `bash tests/test_route_merge_green_prs.sh` (the OK-comment cases).

**Lesson:** a gate that stops a PR early (protected path) never reaches later alerts; hook the alert on every stop reason. Throttle polls that read bulk data (issue bodies) with a timestamp in the state file, and skip them during gh backoff (#669).
