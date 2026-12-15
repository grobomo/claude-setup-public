# Lesson: one environment approval covers only the jobs waiting at that moment (#453)

GitHub's docs do not say whether one approval of an environment covers every job of a run. Two no-op spikes answered it. Spike 1: two `fleet` jobs waiting at the same time, one tap started both. Spike 2: job-b `needs` job-a; the tap approved job-a, and job-b asked again when it reached the gate. So a batch built as sequential gated jobs (`max-parallel: 1`, or a chain of `needs`) costs one tap per job. The fix was one gated job that loops over the requests (decision 0066).

Also: making the jobs wait together is not a safe fix when they share a concurrency group. A group keeps one running and one pending; a third queued job cancels the pending one.

Check: before promising "one tap", count the gated jobs that can reach the gate after the first approval. Proof from a run: `gh api repos/OWNER/REPO/deployments/ID/statuses` shows `waiting` again for the later job.
