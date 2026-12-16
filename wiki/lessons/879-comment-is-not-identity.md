# Lesson: when every actor posts as one login, a comment is not an identity (#879)

Workers, the router and the manager all post to this repo as the same GitHub login. A check "the comment author is the owner" therefore cannot tell a worker from the manager: a worker comment "Manager: OK on HEAD" would have cleared a manager send-back. The first version of #879 did this and the manager sent it back. The trust signal has to be something only the manager can produce: the file `pr-N-HEAD12.ok` that `tools/approve-pr` writes into the manager's own auto-reviews directory (a unix-user permission, not a text claim).

Check: before trusting a signal, ask "who else can produce exactly this?". If the answer includes a worker, use a local file, a signature or a permission instead. Test: an OK comment with no `.ok` file must still leave the ask standing (P29b in tests/test_route_cards_to_workers.sh).
