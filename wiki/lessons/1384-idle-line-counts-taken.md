# Lesson: an idle line must count every skip reason, or the real cause hides (#1384)
Topics: router

On 2026-12-18 three workers idled and the line said only "no worker-ok card in Queued"; 48 cards had open PRs (routes state review), a merge backlog. Count each reason a card is skipped, not only the ones that point at the filer. Test fixtures need an open-PR stub in $T/prs/N, or the router frees the row.
