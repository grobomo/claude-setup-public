# Lesson: a mutant that breaks a loop's exit makes run-mutation hang, so mutate the guard line, not the loop input (#3531)
Topics: testing shell-and-scripts

The symlink guard in uninstall-console-runner.sh walks up with dirname until it hits ROOT. A first mutant replaced the path list with a bare word: dirname of "x" is ".", never ROOT, so the loop never ended and run-mutation ran into its tool timeout. Mutate the single guard line (`[ ! -L "$p" ] || die ...` to `:`) instead: it is caught in seconds.

Check: `tools/run-mutation modules/console-runner/uninstall-console-runner.sh '[ ! -L "$p" ] || die "refusing symlink: $p"' ':' -- bash modules/console-runner/tests/test_uninstall_console_runner.sh` prints CAUGHT.
