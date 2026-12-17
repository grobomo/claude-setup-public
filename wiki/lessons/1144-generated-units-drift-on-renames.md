# Lesson: units written by an installer heredoc drift when files move (#1144)

- A unit copied from git is refreshed by deploy-main; a unit an installer writes bakes in paths ($HERE) and is never refreshed. Rename a dir and the unit keeps the old path (worked only via a symlink; unit-drift #1133 went red).
- Fix: re-render the installer on deploy when it or a file it names changed, with a fixed PATH (a caller PATH with a gh shim first gets baked into the unit).
- One list (unit-installers.list) is read by both deploy and the drift check, so they cannot disagree.
- Test: change the installer, expect the new path; leave it out of the diff, expect no change.
