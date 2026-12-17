# Lesson: a check that reads a file piped in rots when the file moves; make it import the source (#952)

The worker color check read app.css on stdin. When the CSS moved inline into serve-comms-app.py, a standalone run reported "map missing" for every worker, because no one fed it the right input. Now it imports `CSS` from serve-comms-app.py by default (`-` still reads stdin, used by the mutant tests), and WC2 runs it with no input, so it follows the CSS wherever it lives.

Also: while this card was open, #940 gave claude6.. their own colors. The card's own claude6 (orange) clashed with it and was dropped in the rebase; only the check change stayed. Before adding a palette entry, fetch main and look at what is already there.

Check: `python3 -I modules/comms-app/tests/check-worker-colors.py` exits 0 with no input.
