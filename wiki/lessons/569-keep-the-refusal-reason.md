# Lesson: when a gate refuses, keep the reason where the waiting side can read it (#569)

review-worker-pr exited 3 ("empty or too long fix") and the reason went to stderr, which nobody kept. The merge sweep only saw "no saved review yet", so a PR sat with green CI and no explanation. Rule: a tool that refuses writes a one-line reason file next to the output it did not make (`pr-N-HEAD.refused`); the reader of the missing output names it. Also: a model failing a length cap is cheap to fix by asking once more with the cap stated in the prompt.

Check: `tests/test_review_worker_pr.sh` W1-W5 and `tests/test_self_merge_pr.sh` (#569). Removing the `.refused` write makes them fail.
