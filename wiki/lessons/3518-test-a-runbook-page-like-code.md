# Lesson: a runbook page can be tested: count steps, widths, Check/Undo lines and check each --flag against the script (#3518)
Topics: testing wiki-and-docs

A how-to page that names commands drifts from the scripts. tests/test_assisted_console_run_doc.sh reads the page as data: ten steps in order, each with a command block of at most 38 columns, a Check: and an Undo: line, "Needs the user and manager" on every root or credential step, and every --flag found in the named script. It also builds mutant copies of the page and requires each to fail, so the test cannot pass by accident. Argparse flags built in a loop (`"--" + a`) are not literal in the source: match the bare quoted name too.
