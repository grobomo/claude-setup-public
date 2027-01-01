# Lesson: a requeue must clear every counter and block that remembers the failure (#4921)
Topics: planner

A hand requeue wrote a ledger row but the lane's own fail file and its same-input block still remembered the key, so it failed again at once. Tie each piece of retry state to the ledger row, and test "requeue, then run" end to end. Also: a test key must match the real key shape (dl- plus 8 hex), or the ledger reader drops it.
Check: tests/runner/test_planner_user_lane.py test_requeue_resets_the_fail_count.

## RCA (#4921, dl-d72e089a)
Found: 2027-01-01, card #4921 (dl-d72e089a). Evidence is the card text (logs of 07:00-13:10 CST); I could not read live logs or time a real draft from a worker clone, so the wall time per draft is not measured here.

### Symptom
- 17 "lane draft failed" lines since 07:00, all "TimeoutExpired (budget 200s)"; no lane run carded a key that day.
- After #4865, 3 user keys dead-lettered (12:49). A hand requeue at 13:09 ran again and logged "(fail 2)" for all three.

### 5 whys
1. Why no cards? Each per-key draft hit its budget: cap 600 s / 3 keys = 200 s (`draft_lane_keys`).
2. Why too slow? The lane used the main draft command: Opus at `--effort max`, for one key and a tiny feed. Max effort is built for the big multi-item draft. (Hypothesis, not timed here.)
3. Why did a requeue not help? The fail count lived in planner-lane-fails.json and nothing tied it to the ledger requeue row; the same-input block also hid the requeued key from the lane.
4. Why did a timeout reach the manager? Two timeouts meant dead letter at once, though a timeout can be load (swap was high at 12:49).
5. Why no alarm earlier? The 0-cards pain signal (#4865) exists, but the fix it prompts was a hand requeue.

### Same second on 4 lines
Most likely stdout buffering: the lane prints while stdout goes to a file/pipe, so the log wrapper stamps the lines when they flush at the end. Not proven; the errors file planner-lane-errors.jsonl carries a real time per failure.

### Fix (#4921)
- Lane drafts use `--effort medium`; the lane cap is 900 s (3 x 300 s).
- A full-spec key already skips the draft (`spec_item`); a test now pins it.
- A ledger requeue row newer than the last failure clears the fail count, and counts as new input for an hour.
- Two timeouts: one automatic retry after 30 min; only the second dead letter reaches the manager.
- The 0-cards-in-3-runs pain signal from #4865 stays.

### Not done
- Timing a real draft per key: a live check (planner-lane-errors.jsonl, draft_s).
- Rule 7 research (Reddit, Stack Exchange) on bounding headless `claude -p`: Reddit could not be checked from here, see the PR body.
