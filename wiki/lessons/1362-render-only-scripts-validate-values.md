# Lesson: a script that only prints commands must still validate every value it prints (#1362)

Topics: security shell-and-scripts

A "render, never run" script feels safe, but the owner pastes its output into a shell, so a config value like `x; rm -rf ~` becomes a command. The GCP renderer reads KEY=VALUE as text (never sourced) and allows only the characters each id can legally have. Symlink checks need two parts: the file (`-L file`) and its parent directory (`-L dir`); comparing `readlink -f` with `pwd -P` of the same path is always equal and checks nothing (the first test caught this).

Check: `bash tests/test_cloud_access_gcp.sh` (injection, symlink file and directory, missing key).
