# Lesson: a batch job that writes to GitHub needs a per-hour cap, because one rule change can make hundreds of rows due at once (#2990)
Topics: board-and-github shell-and-scripts

#2825 stopped the daily note from pushing a QA watch's due time out, so about 2148 watches came due in two days (154 in the peak hour). qa-close had no cap and each close costs about 3 GitHub writes, near the 500 writes an hour limit. qa-close now acts on at most QA_CLOSE_PER_HOUR (30) cards per rolling hour, oldest due first, counted from a close-times file next to the watch file.

Check: when a change moves many deadlines, count how many fall in the busiest hour times the writes per item, and compare with the API limit.
