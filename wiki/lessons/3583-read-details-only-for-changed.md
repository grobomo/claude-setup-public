# Lesson: fetch per-item detail only for items the cheap list says changed (#3583)
Topics: ingest

A per-item GET inside a loop over all items turns one pass into N+1 calls. Pass the changed set into the view builder (`hub_view(sock, only=...)`) and keep `only=None` as the full read for verify. Put the pass budget check in the one wrapper every hub call goes through, so a slow hub also ends the pass.
