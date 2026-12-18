# Lesson: a systemd user unit shipped in the repo is not installed anywhere until a named step copies and enables it for each user (#1202)

#1142 shipped clean-own-tmp.service/.timer with a README line "copy to ~/.config/systemd/user/", but no worker ever ran that line, and deploy-main filed it as a root (gsu) job because its path-prefix rule (ROOT_RE) matched all of modules/system/.

- Rule: when adding a user unit, add it to the step that installs it (here worker-user-units.txt, applied at each worker run by install-worker-user-units.sh) in the same PR.
- Rule: path-prefix rules ("everything under X is root's") misfire on the first exception; list the exception in NOROOT_RE with a test that the file alone opens no card.
- Check: `tail` the worker run's .err file for "user-units: clean-own-tmp ok".
