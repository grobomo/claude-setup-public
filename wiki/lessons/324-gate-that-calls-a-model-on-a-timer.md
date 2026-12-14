# Lesson: a gate that runs on a timer must not call a model; read the verdict an earlier step saved (#324)

The merge sweep runs every 2 minutes and reuses the self-merge gates. Gate 4 (self-review) starts `tools/review-worker-pr`, which is a `claude -p` call of up to 10 minutes. Reused as-is, every green PR would cost one model call per tick, and a "no" verdict could be re-rolled until it says yes. The router already writes one review per PR head commit (rate-limited, once per hour per card). So the sweep passes `--saved-review`: gate 4 reads that file, checks it names the same PR and head commit, and treats "no file yet" as "wait" (exit 2), never as "run one now".

Second gotcha: `wc -l <"$F" 2>/dev/null` still prints "No such file" when F is missing. Redirections apply left to right, so the input redirect fails before stderr is silenced. Group it: `{ wc -l <"$F"; } 2>/dev/null`.

Check: in the sweep test, the fake `review-worker-pr` writes a marker file when it runs; assert the marker never appears.
