# Lesson: a systemd user unit that calls gh or git needs WorkingDirectory (#1006)

systemd starts a unit in $HOME, not in the repo. Tools that find the repo from the cwd (gh, git) then fail on the live server, while tests run inside the checkout and pass. Set `WorkingDirectory=` in the unit, and test that the shipped file has it and that the installer rewrites it.
