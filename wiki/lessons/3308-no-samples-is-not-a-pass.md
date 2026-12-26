# Lesson: a metric with zero samples must fail a gate, not pass it (#3308)
Topics: testing

`_ok` treated a missing value (None) as inside target, so a day with no replies, merges or ready tasks counted as clean. A gate that reads "no evidence" as "good" can be passed by an idle or broken system. Check for missing data first and give it its own reason (`no data: NAME`), so the reader can tell "quiet" from "slow".
