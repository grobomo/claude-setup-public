# Lesson: test a root plan by running its exact lines in a private mount (#293)

A gsu plan runs as root on the live server, so it can only be run for real once, by the user. To test the plan lines themselves (not a rewrite of them), run them unchanged as fake root: `unshare -Urm` gives uid 0 in a user namespace plus a private mount table, and `mount -t tmpfs none /usr/local` there hides the real folder. `install -o root -g root` works (root maps to you), and the real /usr/local is never touched. This also let a test prove the update is safe while the old tool is still running: a running bash script replaced by `cp` read new bytes at the old offset ("command not found"); `install` writes a new file, so the old run finished (lesson 320).

Gotcha: a step that needs `SUDO_USER` (like `claude-sudo-window install`) cannot run in a gsu plan: steps start with a clean env. Such a step is a `$ gsu-user-action` line the user types, or a plan that installs the files directly.

Check: `bash tests/test_write_gsu_install_plan.sh` cases 12-14; swap `install` for `cp` in the tool and case 14 fails. `ls /usr/local/sbin` is unchanged after the test.
