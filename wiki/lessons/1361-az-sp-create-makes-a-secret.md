# Lesson: `az ad sp create-for-rbac` makes a secret unless given `--cert` (#1361)

Topics: security shell-and-scripts

Without `--cert`, it generates a password. Pass the public cert in the same call, and test that the printed steps never contain a secret flag. Source: learn.microsoft.com az ad sp create-for-rbac (from memory, not re-checked offline).
