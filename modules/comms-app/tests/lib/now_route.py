"""Answer /api/list for the #643 Now-count check without the server.

Used by now_count() in take-screenshots.py. The check needs class
"drop" to stay on the status blocks after a refresh tap. The tap
runs drop(t) at once and again when the api/list?fresh=1 reply
lands; that 2nd drop() first clears every "drop" class, then skips
rows whose fall is already over (g = time since tap > 400 ms).
The old handler called route.fetch() on that fresh request, so the
server re-read the board; on a loaded host that took over 400 ms,
no block kept "drop" and the check failed with "fixture missed the
drop path" (#867). Here the rows are built once, up front, and
every request is answered from them at once: no network wait.
"""
import copy


def now_rows(row, workers):
    """One Now card per worker (900, 901, ...), from a base row d."""
    return [dict(copy.deepcopy(row), n=900 + k, title="now card %d" % k,
                 status="Now", grp="", pin=False, w=w)
            for k, w in enumerate(workers)]


def now_list_handler(row, workers):
    """Route handler for "**/api/list*" (plain and ?fresh=1): fulfills
    the same rows every time and never calls route.fetch()."""
    rows = now_rows(row, workers)

    def handler(route):
        route.fulfill(json=copy.deepcopy(rows))
    return handler
