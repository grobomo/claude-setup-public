# Lesson: a research summary built from search titles is thin; open the top threads and summarize their comments (#2792)
Topics: security workers

The unattended Reddit wrapper summarized only the search listing, so the answer rested on titles. It now opens the top 3 threads that have comments and splits RAW_MAX between them, so one long thread cannot crowd out the rest. A STOPPED read ends the reads but keeps what was fetched. The reader's listing format is not in this repo, so thread URLs and comment counts are matched loosely (a URL with no count is kept).
