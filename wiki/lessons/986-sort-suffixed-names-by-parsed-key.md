# Lesson: file names with a collision suffix ("x-1.json") do not sort after "x.json" as strings; sort on parsed parts (#986)

The role journal names entries `YYYY-MM-DD-HHMMSS.json`. Two runs in the same second need a second name, so the runner adds `-1`, `-2`. As plain strings, `...-120000-1.json` sorts BEFORE `...-120000.json`, because `-` (0x2d) is smaller than `.` (0x2e). "Newest 5 entries" taken from a plain `sorted(os.listdir())` would then pick the wrong file as newest.

Fix used in `modules/claude/role-agents/run-role-agent.py` (`journal_files`): parse each name with a regex into (timestamp, suffix number) and sort on that tuple. Names that do not match are ignored, so stray files (an editor backup, a `.tmp-` file from an atomic write) never reach the prompt.

Check: `python3 -c 'print(sorted(["a-1.json", "a.json"]))'` prints `['a-1.json', 'a.json']`.
