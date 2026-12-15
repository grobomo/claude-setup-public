# Lesson: when a tool reads a new outside source, every test that runs it must fake that source too (#617)

Card #617 gave `tools/audit-manager-role` a third rule: open issues that are not on the board. That means a new outside source (`gh issue list`). Its own test got a fake (env ISSUES), but a second test also runs the tool: the health check test `modules/monitoring/health-checks/tests/test_check_manager_role.sh`. Without the fake there, that test would call the real `gh` with the real board config: on a machine without the config it fails, and on one with it the test depends on live GitHub data.

Fix: one env hook per source (ISSUES, like BOARD and FLAGS), and set it in every test that runs the tool, found with `grep -rn TOOL-NAME tests modules`.

Check: before pushing, grep for every caller of the changed tool and run their tests too.
