# Lesson: once an API list is paged, the max id on the first page is not the newest id; read the reply's own last_id (#3037)
Topics: hub testing

#2352 capped `GET /events` at 100 events and added `last_id`. Two callers still took `max(id)` from the page: the vps-restore scenario (it built a manifest saying 100 while the copy held 102, so receive-backup refused it correctly) and restore-hub's event-id check (a real bug: any hub with more than 100 events failed the restore with exit 3). Small unit-test hubs (4 events) never reached the cap, so nothing caught it.

How to apply: when you add paging to an endpoint, grep every caller for `max(` over its list, and give at least one test more rows than a page.
