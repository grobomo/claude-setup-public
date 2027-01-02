# Lesson: a principle about tool use is enforced from the transcript, not the reply text (#4715)
Topics: workers security

A Haiku judge sees only the reply, so it cannot enforce "check before you agree": that depends on which tools ran. Read the transcript tail in the Stop hook instead (tests use a small jsonl fixture).

- Ask once per turn (`stop_hook_active` passes) so a heuristic can never trap the session.
- Give the block an exit ("say plainly it is unchecked"); a false positive then costs one line.
- `python3 -I` puts no script dir on `sys.path`: load a sibling module with `importlib.util.spec_from_file_location`.
