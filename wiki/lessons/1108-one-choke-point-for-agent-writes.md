# Lesson: route every write an agent script makes through one function that checks an allow-list and logs (#1108)

- A "may only do X" rule written in a plan is not enforced until the code has one choke point (`act()`) that refuses unknown kinds and logs each try, ok or not. Reads get their own guard (`gh_json` refuses write verbs), so a new call cannot slip in as a "read".
- Keep the action log in its own file: the existing l1.log is counted for daily caps, and extra lines would change those counts.
- Test the refusal directly (import the script, call `act("close")`, assert nothing ran); a mutation that disables the check or widens the list fails that test.
Check: bash modules/l1-support/tests/test_triage_issue_with_l1.sh
