# Lesson: test a reader with a sample of its writer's real output plus a drift case, not with names made up to match it (#4571)
Topics: testing

The P0 support watch matched cause names its writer stopped making (#1572 added sub-causes like p0-standby/none-startable); its test used hand-made names, so it passed while the watch stayed silent. Match on the stable part of a name (the state before "/"), keep a sanitized sample of real output next to the test, and add a case that loads the writer and fails when it no longer makes the sample's names. See wiki/rca/0128-p0-support-cause-names.md.
