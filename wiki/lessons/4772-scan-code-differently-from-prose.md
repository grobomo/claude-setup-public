# Lesson: a leak scan for pinned code files must not use the prose keyword rule (#4772)
Topics: review

The reviewer flagged Containerfile, fake_console.py, credential_intake.py and sign_in.py on every review of #4153, though the PR never touched them. They are pinned gsu-file sources, and the scan matched `password = ...` (a variable) and `/home/runner` (a container user). A worker could not clear it, so the PR hit its fix cap. Scan code for hard shapes only (tokens, keys, real home paths); keep the keyword rule for the steps file. Check the cause before editing the flagged files.
