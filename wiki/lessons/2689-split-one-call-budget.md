# Lesson: when a tool makes several calls under one outer timeout, give each step a share that sums below it (#2689)
Topics: wiki-and-docs
<!-- Index: Lesson: split one call budget across steps (#2689) -->

The drafter had one 200 s call inside a 210 s outer limit. Adding a check and a retry means 70 + 50 + 70 = 190 s. Write the sum in the docstring, and make a failed optional step (the check) allow the first result instead of failing the whole tool.
