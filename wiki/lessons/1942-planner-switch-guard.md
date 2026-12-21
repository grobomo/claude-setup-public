# Lesson: a role script's cut-over guard goes first in run(), and the test must also prove "old" still acts (#1942)
Topics: workers testing

Same rule as #1923: check the switch before any stamp, journal or card. Test all three states (new, retired, old); a guard test that only checks "new" passes even if the guard blocks everything. Use the sibling test's phase counts: a plan with no "(built: #N)" yields plan-NAME-1, not -2.
