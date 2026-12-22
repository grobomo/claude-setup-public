# Lesson: a repeating check must count only what happened since its last look, or one old event blocks it forever (#2220)
Topics: qa testing

write-qa-notes counted journal errors since deploy on every run, so an error that stopped days ago held the card's 24 h note every day, and a hand note did not end it. The fix: window start = max(deploy, last note). A test fake that ignores its time argument (here the fake journalctl ignored --since) cannot catch this kind of bug; make the fake honour the window.
