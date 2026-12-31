# Lesson: ansible PLAY RECAP prints changed= before failed=, so a pattern must match that order (#4433)
Topics: testing

The first draft of the real-run box test looked for `failed=0 ... changed=0`, saw no match, and called a clean 5c rerun a failure after a 4 minute run. The recap line is `ok= changed= unreachable= failed= skipped=`: match `changed=0 ` then `failed=0 `.

Check: tests/test_set_up_new_vps_real_run.sh passes on a clean 5d then 5c; run a slow box test once on purpose and print the recap line in its FAIL output.
