# Lesson: a shared backoff punishes everyone for one caller; pace each caller before its calls go out (#4586)
Topics: board-and-github testing
A host-wide block after a GitHub limit answer is right (the limit is per account), but on its own it lets one runaway caller stop the whole fleet. A token bucket per caller, checked before the call, slows only the caller over its budget. Pick the budget from the real log first: here the busiest normal minute was 112 calls, the runaway minute 774 (RCA 0135).
