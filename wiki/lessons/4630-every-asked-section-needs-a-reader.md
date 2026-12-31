# Lesson: a PR-body section the prompt asks for needs a tool that reads it after the merge, or it is lost (#4630)
Topics: testing

The worker prompt asked for a split list, but no tool read it, so merged PRs 3734 and 3653 left their split parts with no owner (RCA 0155). When a prompt asks a worker to write a section, check that some tool parses it, and test that pair: here tests/test_merge_sweep_split_followups.sh. Gotcha: tests that copy a fixed list of tool modules into a temp dir break on a new top-level import; a lazy import inside the function keeps them green.
