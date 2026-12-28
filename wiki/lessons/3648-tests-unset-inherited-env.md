# Lesson: a test of an env-driven script must unset those env inputs first, or it fails when run inside the job it tests (#3648)
Topics: testing

The pain-diagnose test passed in a shell but failed when the diagnose unit ran it (c-938): that unit exports PAIN_DIAGNOSE_INLINE=1, so the job skipped systemd-run and "unit args" found no args file. Fix: `unset` every env input the script reads at the top of the test. Check: run the test with each var set (`PAIN_DIAGNOSE_INLINE=1 bash tests/X.sh`).
