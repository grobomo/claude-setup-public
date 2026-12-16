# Lesson: path-based CI selection misses indirect imports (#800)

PR 561 (#784) changed modules/comms-app/ask_rules.py and was green, yet main went red: tools/select-ci-jobs picks jobs by the paths named in their YAML and tests, and tools/secretary imports ask_rules through `os.path.join(..., "modules", "comms-app")`, which no path regex sees. The `secretary` job was skipped, and a skipped job looks green. The broken test (L1: "  rn board list" must be refused) first ran on main, and every later PR inherited the red check.

Also: a "first word is on PATH" check misses shell aliases such as the phone's `rn`. Name aliases explicitly.

Check: when main turns red, find the merge that added the failure and look at which jobs its PR actually ran (`gh pr checks N`, "skipping" rows), not only whether it was green. Fix for the gap: #799.
