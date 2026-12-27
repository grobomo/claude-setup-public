# Lesson: a JSON field used as a marker can be an empty object, so test for the key (`"pull_request" in s`), not its truth value (#3568)
Topics: board-and-github testing

GitHub's timeline marks a cross-reference from a pull request with a `pull_request` object on the source issue. `s.get("pull_request")` treats an empty `{}` as "not a PR". My own test fixture had `{}` and the check missed the PR, which is how this showed up. The key check is right whatever the object holds.

- How to check: give the fixture the smallest valid value (`{}`, `[]`, `0`, `""`) and see that the code still finds it.
