# Lesson: when a config keeps two copies of one list, add a check that they match (#1450)
Topics: workers shell-and-scripts
<!-- Index: Two copies of a list need a check (#1450) || push and pull_request paths -->

test-modules.yml carries the same `paths:` list under `push` and `pull_request`, and tools/select-ci-jobs reads only one. Editing one copy would make PRs and main pushes run different jobs, silently. tools/check-workflow-push-triggers now compares the two sets (order and block-versus-inline form do not matter) and names the paths only one side has. Its first run found a real case: vps-idempotence.yml lists its own file under pull_request only. Rule: if you must duplicate a list, add the check in the same change. Source: #1450, #1438.
