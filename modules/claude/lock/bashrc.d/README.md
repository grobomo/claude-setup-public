# modules/claude/lock/bashrc.d

Template for ~/.bashrc.d/claude-setup.sh, read by every login shell of the user.

## Parts
- `claude-setup.sh.in`: aliases `cl` (continue), `claude` (both under the lock) and `w` (attach to the work session). `@LOCK_DIR@` becomes the lock module path.

## Change it
Edit the template, then run `install-lock.sh` (it renders with sed and backs up the old copy outside ~/.bashrc.d, since every file there is sourced). Never edit the installed copy.

## Check
    bash modules/claude/lock/tests/test_lock.sh
