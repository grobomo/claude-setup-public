# Lesson: a label that every automated stage drops needs a named owner, or its items pile up unseen (#1728)
Topics: workers board-and-github

On 2026-12-26 the session facts listed 47 "Manager step from PR N" cards, Queued for 1 to 10 days. The merge sweep files each one with the label `manager` (tools/route-merge-green-prs, `"--label", "manager"`). The router skips manager cards, and the planner feed drops them too (modules/runner/collect-planner-feeds, `DROP_LABELS = {"blocked", "manager"}`). So no automated stage ever saw them. The only owner was the manager, and the manager is meant to stay out of the pipeline (#1420).

The same hour showed the same pattern for decision records: 43 records still said "Status: proposed", some already in force for weeks, because no stage brings a proposed record to the manager.

Fix (delegated, dl-41838935 and dl-30e52740): the planner feed keeps manager-step cards and turns each one into a worker card or one decision line; the session facts count proposed records.

Check: when you add a label or status to a drop or skip list, grep every stage that reads cards (router, planner feeds, sweep) and name the one that still owns those items. A count in the session facts alone is not an owner: it showed 47 for days.
