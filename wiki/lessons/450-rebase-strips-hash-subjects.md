# Lesson: `rebase --continue` after a conflict drops a commit subject that starts with "#" (#450)

Our subjects start with the card number (`#450 Plan: ...`). After a conflict, `git rebase --continue` reopens the message in the editor and cleans it, and the default cleanup removes every line starting with `#` as a comment. With `GIT_EDITOR=true` nothing warns you: the commit's subject became the next line (the Co-Authored-By trailer).

Fix: continue with `git -c core.commentChar=';' rebase --continue`, or amend afterwards with `git -c core.commentChar=';' commit --amend --cleanup=verbatim -m "$OLD_MESSAGE"`.

Check: `git log -1 --format=%s` after every conflicted rebase; the subject must start with `#CARD`.

Source: PR 347 rebase on 2026-12-15; `git commit -h` ("how to strip spaces and #comments from message").
