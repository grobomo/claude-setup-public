# Lesson: when code picks a command out of card text, match it strictly (#5404)
Topics: workers testing

The manager-steps kind first took any words after a tools/ path as arguments. "Run tools/alpha and tools/beta" then read as ONE command with arguments "and tools/beta", so a two-step card was run as one. The test for "two commands is hand" caught it. Rule: a command picked out of free text takes flags only, counts distinct commands, and reads the card body only (a comment from anyone could add a command).

Check: bash tests/test_chore_kind_manager_steps.sh, case 3.
