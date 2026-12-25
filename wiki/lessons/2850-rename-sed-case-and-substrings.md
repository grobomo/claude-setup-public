# Lesson: a bulk rename must protect look-alike words and case (#2850)
Topics: deploy-and-services

Renaming "pod" with sed touched podman files too: my protect step lowercased PODMAN (CHECK_PODMAN became CHECK_podman) and a fake "pod255". Rule: restrict the file list to files whose base text has the old word outside the protected ones, protect with a placeholder that keeps case, then check `git diff` for files you did not mean to touch. Gotcha: a stash pop after a mixed rename shows renames as A plus D until `git add -A`.
