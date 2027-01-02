# Lesson: a card can already be fixed on main; reproduce with a fixture before coding (#5408)
Topics: testing workers

The card blamed the filer and ledger for a "retry" newest row. A 20 h fixture showed main files and lists it (since #4980), so the useful change was the missing test plus an RCA, not new code. Check: bash tests/test_delegate_retry_pending.sh.
