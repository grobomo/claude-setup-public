# Lesson: check whether the reader can open a link by asking as the reader, not as the router (#962)

#627 put a fetch command for each screenshot into every worker prompt. The router could read the image repo with its own token, so the step looked fine, but worker accounts get 404 there by design: every worker fetch failed, and workers ended in FLAG.

Fix: route-start asks once, as the worker (`as-worker WORKER img-check gh api repos/R --jq .id`), and caches the answer a day. A worker that cannot read gets the manager's "Saw:" lines inside the DATA block instead; a remote worker, which cannot be asked from here, is treated as "cannot read". An image with no Saw: line holds the start rather than sending the worker in blind.

Rule of thumb: when one account builds instructions that another account runs, test each step with the second account's rights. Prefer handing over what the reader needs (a description) over handing out more access.

Check: `bash tests/test_card_images.sh` (R1b, W1-W10).
