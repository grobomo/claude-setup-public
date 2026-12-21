# Lesson: a cache served from memory is still slow if its background refresh holds every shared slot the request path needs (#1397)
Topics: comms-app testing

After #1122 and #1130 the list was served from cache, yet requests still took up to 50 s. The cause was not the cache: `gh()` allows 2 calls at once (`GH_SLOTS`), and the background list refresh ran two slow reads in parallel (newest comments, open-issue pages) for 16-40 s. Every request that needed one quick `gh` call (`/api/issue/N`, the manager-card read in `/api/list`) waited for a slot.

Fix: background readers mark their thread (`GH_BG.on`) and also take `BG_SLOT` (1), so they never hold more than one of the two slots. Thread-locals are not inherited: helper threads spawned by a background reader copy the mark by hand.

How to check: tests/test_comms_bg_list_slot.sh starts a refresh against a fake gh that sleeps 3 s and times a request-path call (must be under 1 s; it was 2.6 s before).

Rule: when moving slow work to the background, also check every shared limit (semaphores, pools, locks) it holds; reserve capacity for the foreground.
