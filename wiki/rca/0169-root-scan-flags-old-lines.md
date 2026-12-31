# RCA: the root scan flags old lines in files the PR does not touch (#4693)
<!-- Index: RCA: root scan flags old lines || #4693, part of #1728 -->
Topics: workers testing

## Symptom
PR 4093 (#4572) re-pinned one file in wiki/queue/3512.steps. The auto-review answered "has a secret or home-path shape" for 4 other SRC files (Containerfile, fake_console.py, credential_intake.py, sign_in.py). The hits were `WORKDIR /home/runner` and names like `password =`. 5 fix runs, cap hit. PR 4164 was blocked the same way.

## 5 whys
1. Why refused? root_findings scanned every SRC listed in the steps file, whole file.
2. Why whole file? #4369 asked "is this file safe to install as root", with no notion of what the PR changed.
3. Why a problem? The worker cannot fix lines that are already on main, so each fix run could only fail again.
4. Why was `password =` a hit? SECRET matches the name shape, not a value; ordinary code has it.
5. Why no test caught it? Tests only used fresh files with one bad line; none had old hits on the base.

## Fix
Decision 0328: a hit counts only if the same (kind, line) is not already in that file at the merge base. Old hits are listed once on stderr as info. The pattern is not narrowed, so new content stays strict.
