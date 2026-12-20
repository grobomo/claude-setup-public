# Lesson: every exit path of a state machine that owns an outside resource must release it, including "nothing left to do" (#1657)
Topics: workers testing
<!-- Index: Lesson 1657: release on the empty exit || batch draft PRs left open -->

The merge sweep (tools/merge_batch_sweep.py) owns a draft batch PR. Its give-up and rebuild paths closed it, but the path where prune emptied the queue (all members merged elsewhere) only deleted bisect.json. The draft PR stayed open forever: six of them piled up (#1415, #1425, #1427, #1428, #1435, #1439) and showed in route-prs.

Check: list every `return` / `save(ctx, None)` in the owner and ask "who frees the PR, lock or file here?". A test per exit path: build the state, run one tick, assert the resource was released (fake `call` that records `gh pr close`).
