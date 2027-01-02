# Lesson: a reviewer of the reviewer needs its own code, a deterministic floor and a closed default (#4843)
Topics: workers testing

Removing the judge (0302) is not the same as adding an independent one. Put a regex scan before the model so it cannot talk past it, read CI instead of running PR code, and make every error, timeout or odd answer a refusal. Gotcha: check "touches my own files" before "is it in scope", or a PR that edits only the reviewer is answered "not mine".
