# Lesson: pin a retention default to the consent files with a test, so the two cannot drift (#3825)
Topics: deploy-and-services testing
A role default that must equal a legal value (smallest retention_days in wiki/legal/consent-profiles/) is checked by a static test that reads both, and run-mutation with default+1 proves it fails (#1199).
