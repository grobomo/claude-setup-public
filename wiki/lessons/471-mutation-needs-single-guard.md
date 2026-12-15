# Lesson: a mutation that still passes may mean a double guard (#471)

The watchdog skips remote checks unless ROUTE_REMOTE=1, and the router's roster() checks the same variable. When I mutated the watchdog's own guard out, all tests still passed: roster() returned None anyway. That is not a missing test; the behaviour is protected twice. Report it as such, and mutate something only one line guards (the pid compare, the once-per-hour gap) to prove the tests bite.

Also: a fake ssh given through ROUTE_SSH replaces the whole prefix, so options in the default prefix (BatchMode) are invisible to it. Test the default constant on its own.

Check: mutate the pid compare to True; "remote pid differs" must fail.
