# Lesson: REPO names the board repo here, so a tool that reads merged PRs must not default to it (#3782)
Topics: board testing

The weekly note took `REPO` first, but `REPO` can name the board repo (card #3782), so merged code PRs would come from the wrong repo. Use a tool-specific name (`NOTE_REPO`), then `PUBLIC_REPO`, and name the repo tried in the no-data line so a wrong source is visible.
