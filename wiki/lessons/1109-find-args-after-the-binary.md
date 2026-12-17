# Lesson: in a test, find a command's arguments by position after its binary, not by the first matching flag (#1109)

The leak-scan Haiku review builds its command as a `systemd-run --user --scope -p MemoryMax=...` prefix plus `claude -p PROMPT ...`. My test looked up the prompt with `cmd.index("-p") + 1` and got `MemoryMax=250M`: the memory-cap prefix uses the same short flag as `claude -p`. The test failed on correct code. The fix: `cmd.index(CLAUDE) + 2`, so the lookup starts at the binary it means.

The same trap hits any wrapper prefix (`timeout`, `nice`, `systemd-run`, `sudo`): flags in the wrapper shadow flags of the real command.

Check: a test that reads a flag's value out of a built command anchors on the binary name first, or on a flag only the real command has.
