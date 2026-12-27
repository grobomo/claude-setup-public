# Lesson: cap a feed's rows per kind and put the overflow in one count row (#3534)
Topics: planner

One noisy kind (30 failed jobs) would drown the planner's feed. Keep the newest few rows, then one row with the count and ids, so nothing is hidden and the size stays bounded.
