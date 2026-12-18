# Lesson: key a walker finding by flow and step, never by view or mode (#1132)

The same layout problem shows at 390 and 375 px, light and dark. If the finding key holds the view or mode, one problem becomes four keys and four cards. Name the files by view and mode, but build the key `ux:FLOW-STEP:RULE:ELEMENT` from the flow and step only, then dedupe by key. A test runs one problem at two views and expects one finding.

Check: `python3 -I modules/claude/role-agents/ux-walker/tests/test_flows.py` (check 3c).
