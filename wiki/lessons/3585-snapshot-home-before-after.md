# Lesson: a how-to's undo steps are only proven by listing HOME before and after the run (#3585)
Topics: testing wiki-and-docs

The quickstart CI ran every block but never checked that the Uninstall section removed what the steps made. Running the real page showed two leftovers nobody had listed: `~/.claude.json` (made by the installer) and the downloaded `i.sh` and `set-up-new-vps.md`. Also, the test pinned "2 skips" for a page that had grown to 14, so it had failed unnoticed.

Check: `tools/run-quickstart-blocks` prints `left behind: PATH` and exits 1 for each new file or symlink; compare counts with the page (grep) instead of fixed numbers.
