# Lesson: a gate that accepts user words from one channel must cover every channel the user uses (#5198)
Topics: workers testing
<!-- Index: Lesson 5198: quote gate covers GitHub asks || delegate --quote-item -->

The --priority user gate (#4142) only read chat logs, but GitHub issues are the user's main channel, so a real user ask on GitHub was refused and queued behind older keys. `tools/delegate --quote-item ID` now checks the quoted span against the stored secretary item. The secretary stores only owner-authored text, and delegate also refuses L-tagged posts, status notes and non-post kinds, so a worker quote cannot pass as the user's.

Check: `bash tests/test_delegate_quote_item.sh`.
