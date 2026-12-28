# Lesson: log the plain terms line by comparing it with the page's own Version line (#3608)
Topics: security wiki-and-docs

The plain "I accept terms vN" line has no hash to check, so the recorder takes vN from the terms page and refuses any other text. The sha256 of the whole page goes in the log, so a later edit of the page is visible.
