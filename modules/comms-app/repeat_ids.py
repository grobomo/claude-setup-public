"""repeat_ids.py: the same new-issue id never makes two issues (#959).

The page sends a client-made id with POST /api/new. If the first try
never seemed to arrive (or answered too late), the page sends the same
id again; the second call must return the first issue, not make a copy.
claim() says who creates it; done() stores the issue number; release()
frees the id when the creator failed (so a retry may try again).
In memory only (a restart forgets: a retry then is a new try). Stdlib only.
"""
import re, threading, time
from collections import OrderedDict

ID = re.compile(r"[A-Za-z0-9_-]{8,64}")


class RepeatIds:
    def __init__(self, cap=200):
        self.cap, self.lock, self.d = cap, threading.Lock(), OrderedDict()

    def claim(self, cid, wait_s=0):
        """-> (n, owner). owner True: you create the issue, then done().
        owner False and n set: the issue exists, return it. owner False
        and n None: the first try is still running after wait_s."""
        end = time.monotonic() + wait_s
        while True:
            with self.lock:
                e = self.d.get(cid)
                if e is None:
                    self.d[cid] = {"ev": threading.Event(), "n": None}
                    while len(self.d) > self.cap:   # drop the oldest
                        self.d.popitem(last=False)
                    return None, True
                if e["n"] is not None:
                    return e["n"], False
                ev = e["ev"]
            left = end - time.monotonic()
            if left <= 0 or not ev.wait(left):
                return None, False
            # the creator finished or gave up: look again

    def done(self, cid, n):
        with self.lock:
            e = self.d.get(cid)
            if e:
                e["n"] = n
                e["ev"].set()

    def release(self, cid):
        """The creator is leaving: free the id unless it made an issue."""
        with self.lock:
            e = self.d.get(cid)
            if e and e["n"] is None:
                del self.d[cid]
                e["ev"].set()
