# Lesson: a "root installs this" regex must exclude files that never run here (#499)

deploy-main opened a "Needs gsu plan" card for any file matching ROOT_RE, including tests and files that only run in GitHub Actions or on a remote VPS. Root never installs those here, so the cards were noise. Fix: a second regex (NOROOT_RE) drops them after ROOT_RE matches, with the reason in a comment. Keep the roles that Ansible applies as root.

Also: `printf "- %s\n" "$files"` on a multi-line variable prefixes only the first line. Loop per line, or put the prefix in the format for each line. A mixed test (some files kept, some dropped) exposed it.

Check: `bash tests/test_deploy_main.sh`; remove the NOROOT_RE filter and both new checks fail.
