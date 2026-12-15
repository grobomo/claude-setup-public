# Lesson: when two views must match (a bubble and its card), derive both from the same facts, and test the pairs, not each view (#463)

The comms app shows a status bubble per Claude and a colored Now card per worker. The page puts each busy bubble on top of the Now card with the same color. They came from two code paths: `status_blocks()` (bubbles) and `issue_list()` + `now_workers()` (cards). Each path was correct on its own, and each had its own tests, yet a busy worker bubble could have no card in its color:

- `now_workers()` kept the first name per card, and the manager's status dir is read first. When the manager's task line named a worker's card ("#484 reading your comment"), the card turned manager-purple.
- A worker whose task line named a closed issue or a PR got a busy bubble, but the list only has open issues, so there was no card for it.

Fix: the bubble asks the list's own facts (`has_now_card()` reads the cached open-issue list), and the card prefers a worker over the manager. Unknown (list not read yet) keeps the bubble: never hide a busy worker on a guess.

Check: for every pair of views that must agree, write one test per way they can disagree (same card, two owners; owner on a card the other view cannot show), not only a test per view.
