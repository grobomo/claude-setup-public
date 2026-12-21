# Lesson: a "no data" result can mean you read the wrong account's state dir, not that the data is missing (#1719)
Topics: workers testing

The acceptance check gave "no data" for every metric. The cause: its default path is the caller's own `~/.local/state`, and the live writer runs as another user whose home is mode 700. Before reading a "no data" as a pipeline fault, check that the file exists for the account you run as (`ls FILE`) and which unit writes it (`%h` in a user unit = that user's home).
