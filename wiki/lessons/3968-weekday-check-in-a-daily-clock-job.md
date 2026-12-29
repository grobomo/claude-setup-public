# Lesson: an "at" clock job runs daily, so a weekly job checks the weekday itself and the test pins it (#3968)
Topics: deploy-and-services testing
jobs.py has no weekday option. A weekly job exits 0 with a log line unless `date +%u` matches, reads the weekday from an env override (WDR_DOW) so tests can pin it, and a mutation that drops the check must fail the Monday-to-Saturday cases. tests/lib/fake-systemd-run clears the environment, so a test feeds the unit its tool settings through files in a stub tree, not env vars.
