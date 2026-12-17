# Lesson: a sweep that moves cards must treat every open ask as "someone is waiting", not only the newest marker kind (#1165)

Old asks (before #582) have no ask-kind marker, so "no approval marker" did not mean "no ask". Test the old-data case, not only the new format.

Test-ask (ok|problem) cards go to Verify wherever the sweep looks (Waiting and Pending). A fix in one column needs the same check in the sibling column; mutate each branch to prove its test bites.
