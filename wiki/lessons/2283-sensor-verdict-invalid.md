# Lesson: a review verdict is only valid if the review saw what changed (#2283)
Topics: testing review-and-merge

RCA 0023: auto-review read files the last push never touched, so a body-only fix got a verdict that said nothing about it. The sensor compares the files changed in the last push with the files the review looked at, and also rejects an empty verdict. Check the input the judge saw, not only its answer.
