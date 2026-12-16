# Lesson: check r.ok and Array.isArray before caching a fetch reply (#796)

The comms app stored a 401/502 JSON error reply from api/list as the cached list (2026-12-16). On the next load, show() called d.slice on an object and crashed before the app's own fetch ran, so the error then survived every refresh.

- A fetch().then(r => r.json()) succeeds for error replies too. Before a reply goes into a cache, check r.ok and the expected shape (Array.isArray).
- Read the cache through one guard that drops a bad value, so one poisoned write cannot break every later load.
- Check: `python3 modules/comms-app/tests/test_list_error_reply.py`; remove the Array.isArray check in live() and it fails.
