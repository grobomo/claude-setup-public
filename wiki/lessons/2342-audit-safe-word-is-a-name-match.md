# Lesson: the card-repo audit's safe check is a name match, so a wrapper module with another name hides a converted tool (#2342)
Topics: testing github

tools/board already resolved its add repo through board_card_repo (#1689), yet tools/check-card-repo-audit kept flagging it: the audit looks for the words board_repo, full_ref or manager_repo, and "board_card_repo" contains none of them. The real gap was elsewhere: per-card calls (block, move, adopt, parent unready) still used the worker REPO. Fix both: route per-card calls through board_repo.resolve_bare, and prove it with a fake gh where the card exists only in the manager repo.

- Read why an audit flags a file (which regex hit) before "fixing" it; a grep-based gate can pass on a word, not on behaviour.
- So the behaviour needs its own test; the audit alone would pass on a comment.
