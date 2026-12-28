# Lesson: a sensor input that was never written is "unknown", not bad input; only a partial, stale or future input set is a failure (#3841)
Topics: monitoring testing

Context: write-pain-readings exited 1 every pass on a fresh host because worker-pr-stale and state-mismatch had no producer output yet, so the clock summary always said "failed" and real failures drowned.

Rule: tell apart "no file of the set exists" (print `unknown NAME: no input yet`, store nothing, keep exit 0) from "some files exist but one is missing, stale or dated in the future" (bad input, exit 1). And when a step fails, put the failing part's own stderr name on the summary line, so a phone reader sees `write-pain-readings (data-wiped: ValueError: x)`, not just the step name.
