# Lesson: claude --help is not the full flag list, and a run with no login proves nothing about a cap (#2732)
Topics: workers testing

The first caps spike (#2717) ran on an account with no login. It saw `--max-turns` missing from `claude --help` and wrote "do not rely on it"; for `--max-budget-usd` it could only say "not proven". The logged-in run showed both stop a run, and the CLI docs list `--max-turns`. The howto, role README and a test then said the opposite of the facts until #2732.

Check: before calling a flag unsupported, read the CLI docs and run it logged in; "unverified-not-logged-in" means unknown, not absent. Do not write advice from an unknown.
