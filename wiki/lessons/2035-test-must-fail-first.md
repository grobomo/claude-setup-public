# Lesson: a status test is vacuous if the status ends the scenario (#2035)
Topics: testing workers

The #2035 test first moved the only P0 sub-card to Verify. The router then saw "all sub-cards done", dropped P0, and the check never ran, so the test passed even with the filter removed.

- Run the mutation before trusting a new test; here the first mutation run still showed 8 passed, which exposed it.
- Keep a second open sub-card in the scenario so P0 stays active while the card under test changes status.
