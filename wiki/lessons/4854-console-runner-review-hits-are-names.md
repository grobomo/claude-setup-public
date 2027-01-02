# Lesson: the four console-runner review hits are names and a container path, not secrets (#4854)
Topics: security workers

Auto-review of PR 4287 (head 6d2b0d0) lists four files for "has a secret or home-path shape" (SECRET in tools/review-worker-pr). It reads them only because wiki/queue/3512.steps pins them as gsu-file sources. Step 0, matched text per hit (grep of the same regex):

- modules/console-runner/Containerfile:11 `/home/runner`: the WORKDIR of the image's own user, a container path, not a host home.
- modules/console-runner/fake_console.py:42,44,157 `password=`, `self.password =`, `"password", ...`: the name of a parameter of the fake console, default `fake-pass`, no real value.
- modules/console-runner/credential_intake.py:116 `secret = read_secret()`: a variable that holds the typed value at run time; the file holds none.
- modules/console-runner/sign_in.py:52 `password = _password(run.cred.path)`: a variable name, the value is read from a file at run time.

No real secret or home path: nothing removed, no re-pin. Reshaping would change the sha256 pinned in 3512.steps for gsu-file, and weakening the check is not allowed. The regex should learn to skip these shapes: already tracked in #4785 (dl-aa76d6e3), same cause as lesson 4846. Two PRs (4285, 4287) did not touch these files, so no edit there can clear the hits.

Check: `grep -nEi 'gh[pousr]_[A-Za-z0-9]{10}|(token|password|secret)\s*[=:]|/home/' FILE` and read each hit.
