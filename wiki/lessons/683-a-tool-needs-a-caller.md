# Lesson: a step nobody calls is not done; ship the caller with the tool (#683)

`approval-queue queue-ask` was built, tested and documented (#495, #576), but nothing ran it: no timer, no hook. The manager moved #661 to Pending approval and told the user "plan queued"; the user typed gsu and got "No sudo plan" (#671). #645 was the same gap on the other side of the run (`after` had no caller until the gsu watcher called it). Tests of the tool passed both times, because a unit test calls the tool itself and never asks "who calls this in production?".

Fix pattern: put the caller (timer, hook, watcher) in the same PR as the tool, with a test that runs the caller, not only the tool. Make the move that depends on it say what happens next (`board move N "Pending approval"` prints "queue-ask will stage it"), so a wrong belief shows up at once.

Check: for every new subcommand, grep for its name outside its own file and tests. No hit in a unit, hook or script = no caller.

Source: https://github.com/grobomo/claude-setup-public/issues/671 (the "No sudo plan" report), https://github.com/grobomo/claude-setup-public/issues/645 (`after` without a caller), and command output: `git grep -n queue-ask a630bcb -- modules tools` (the commit before this PR, excluding the tool and tests) finds only a comment in tools/board and a marker regex in tools/secretary, no caller.
