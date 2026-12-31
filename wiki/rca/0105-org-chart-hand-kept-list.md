# 0105: org chart test kept its own list of parts and missed the receptionist
<!-- Index: RCA 0105: org chart hand-kept part list missed the receptionist (#4420) -->

Found: 2026-12-30, from the user's question "how do we know we're not missing any agents?" (#4420). Fix: the PR of #4420.

## Symptom
wiki/howto/agent-org-chart.md had no entry for the receptionist, and tests/test_agent_org_chart.sh stayed green.

## Cause chain (5 whys)
1. Why green? The test only asks for entries it knows about.
2. Why did it not know the receptionist? Units and clock jobs come from modules/ (found by search), but the named parts were a list typed into the test (#3878).
3. Why a typed list? A part such as the router or a worker has no unit file or manifest to find, and no tool named them.
4. Why was nothing else looking? The test read only the repo. It never looked at what runs: units, cron, claude processes.
5. Why was that allowed? #3878 asked for completeness of the page against files, and nobody asked for a check against reality.

## Fix
- The named parts come from tools/check-org-chart-live --named: core parts in one place plus workers from the roster file.
- The receptionist has an entry.
- The same tool, run daily by a clock job, lists running parts the page does not name and raises each once.
- The page says in plain words what is checked and what is not seen.

## Prevention
- tests/test_clock_job_check_org_chart_live.sh fails the chart test on a copy without the receptionist entry.
- Pattern to watch: a test that checks a page against a list the same author keeps by hand.
