# Lesson: before blaming a change for a CI fail, look at other PRs' runs of the same job (#1447)
Topics: testing board-and-github

A red job on one PR is not proof that the PR broke it. If the same job fails the same way on an unrelated PR, or on main, the cause is a flake or a problem on main, and editing the PR wastes a fix run.

Check: the PR note on a CI fail names one other run of the same job (pass or fail) that was compared.
