# Lesson: when a gate refuses a card, re-file it; and test a gate on all real cases (#4527)
Topics: board-and-github testing

A topic gate on `board add` (#4271) was tuned on 5 cards and refused 16 of 137 real ones, because track cards name files, not words. Two fixes: pass a card whose Files: line names a track path, and have the split loop re-file a refused draft without the assign label so it is never lost. Replay a gate over every real case before merging; 5 samples hid 10 misses.
