# Lesson: a sibling runner reuses the sign-in code and its summary tool imports the block check, never copies it (#4196)
Topics: security testing

`run_change.py` got `--credential` and `--sign-in-user` by importing `sign_in_first`, `credential_refusal` and `CRED_TTL_S` from `run_survey.py`; `change_summary.py` imports `sign_in_block` from `survey_summary.py`. One definition of the block shape means the two summaries cannot drift apart.

- A change log counts exactly one click and one type record. The sign-in block lines are left out of that count by index, so a second click or type anywhere else is still refused.
- The sign-in types go to the console too: a test on typed text must expect user, password, then the key, not the key alone.
- `check_run_done.py` reads only the chain and the last two lines, so the extra sign-in lines do not break it.
