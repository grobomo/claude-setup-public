# Lesson: restart an all-time gate at a mark that a machine checks, not by a time window (#3033)
Topics: workers testing

An all-time "0 bad" gate blocks forever after one failure. A sliding window forgives failures by waiting. A restart mark, accepted only when gh shows the fix merged after the last failure, keeps the bar hard and restarts the evidence. Store the mark under a new entry type, so old readers ignore it and the change undoes by revert. Gotcha: a mutation that only weakens one half of a check (state vs merge time) can survive, because test fixtures fail both halves; mutate the whole check.
