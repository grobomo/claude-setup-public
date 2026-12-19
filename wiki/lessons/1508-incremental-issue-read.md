# Lesson: read only what changed, and still do a full read now and then (#1508)
Topics: comms-app

Reading 1080 open issues took 11 serial pages (15-40 s). GitHub's issues list takes `since=T` (changed after T): merge by number (open replaces, closed removes). A periodic full read catches what `since` cannot (transfers, deletes). Start `since` a minute before the last read began, so a change during the read is not missed. Source: GitHub REST "List repository issues", `since` parameter. **Lesson:** an incremental sync needs a safety overlap and a periodic full resync.
