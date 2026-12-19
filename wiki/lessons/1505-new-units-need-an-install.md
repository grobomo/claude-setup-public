# Lesson: a deploy that only refreshes installed units never starts a unit that is new in the commit (#1505)
Topics: deploy-and-services shell-and-scripts

PR 1123 (#1378) added qa-notes.service and .timer to install-continuous-work.sh. deploy-main only copied units that were already in the user unit dir (sync_units, rerender_units), so the new timer never started and no QA notes ran until the manager re-ran the installer by hand (#1420).

Rule: a step that "keeps installed things current" must also handle the thing that is new. deploy-main now finds .service/.timer files added in the deployed commit that are not installed, runs each installer under modules/ that names the unit once (they are idempotent), and logs "installed new unit X via INSTALLER". A failing installer only warns.

Check: tests/test_deploy_main.sh, the "1505:" lines.
