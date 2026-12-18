# Lesson: check idempotence by the second run recap, not the exit code (#1274)

A playbook that changes something every run still exits 0. Parse `changed=N` in the recap of run two. Prove the check with a fixture that always changes (a shell append) and mutate the check to see the test fail.
Topics: deploy-and-services testing
