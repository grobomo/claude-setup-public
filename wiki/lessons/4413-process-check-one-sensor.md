# Lesson: a card that names a sibling sensor may name one that is not merged (#4413)
Topics: security testing

Card #4413 said "same live sensor as dl-cf0c9398", but no such code was in main. Grep the repo and open PRs first; when it is missing, write one small shared function (`list_procs(host)`) used for local and remote, and say so in the decision record, so the sibling can swap in later.
