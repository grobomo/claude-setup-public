# Lesson: a guard that reads a lagging local copy refuses wrongly (#389)

`secretary say` refused "would hide the open question" after the user had answered. The guard looked only at the local item queue, which fills by polling GitHub. The app moves the card the moment the user answers, so for up to one poll interval the answer existed on GitHub but not locally. Fix: when the local copy says "open", ask the source of truth (GitHub) before refusing; on a gh failure keep refusing (fail safe).

Check: tests/test_secretary_say.sh Q6-Q8 (fake gh serves comments; claude, outsider and old comments must not count).
