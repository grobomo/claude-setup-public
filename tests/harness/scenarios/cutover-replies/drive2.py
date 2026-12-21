"""cutover-replies, second half (#1879, plan rebuild-phase-5 step 8).

1 Wake: with replies=new, a Wake tap (modules/comms-app/hub_wake.py, the
  same call the button makes) writes the hub event and wake_dispatch runs
  a dispatch pass that starts the waiting reply task. Under old a tap
  starts nothing; with no hub the tap still returns (False).
2 72 h on the fake clock, one comment every 3 h. Each hour the new path
  drafts replies for unanswered items (it reads the thread first), then
  the old path takes its tick, then the drafts are written with
  replies_live.send_reply. At h 30 break-glass: the switch goes to old by
  hand while drafts are in flight; at h 48 the switch goes back to new.
  Check: every comment has exactly one reply (none lost, none twice).
  The write-time switch check is what stops an in-flight draft from
  posting after the break-glass: skip it and an item gets two replies.
Env from run-scenario and run: HUB_SOCK REPO HARNESS_DIR CUTOVER_STATE.
"""
import importlib.util
import json
import os
import subprocess
import sys

sys.path.insert(0, os.environ["HARNESS_DIR"])
import runnerlib as L  # noqa: E402

REPO = os.environ["REPO"]
SOCK = os.environ["HUB_SOCK"]


def load(name, *path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(REPO, *path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


rl = load("replies_live", "modules", "phase5", "replies_live.py")
hw = load("hub_wake", "modules", "comms-app", "hub_wake.py")
hub = rl.HubClient(SOCK, token="harness")


def switch(word):
    subprocess.run([os.path.join(REPO, "tools", "cutover"), "replies", word],
                   check=True, capture_output=True)


def cursor():
    ev = L.api("GET", "/events?after=0")["events"]
    return max([e["id"] for e in ev] or [0])


def now():
    return L.api("GET", "/time")["now"]


# --- 1 Wake tap starts a dispatch -----------------------------------
switch("new")
task = rl.reply_task(hub, {"id": "w1", "repo": "o/r", "number": 6}, now())["id"]
L.set_script([{"say": json.dumps({"status": "done", "summary": "replied"})}])
roles = L.roles_dir()
outs = []
c0 = cursor()
_, ran = rl.wake_dispatch(hub, c0, lambda: outs.append(L.dispatch(roles=roles)))
L.check(not ran, "no tap yet: no pass")
L.check(hw.write_wake(SOCK, "claude", now()), "tap: the hub took the Wake entry")
c1, ran = rl.wake_dispatch(hub, c0, lambda: outs.append(L.dispatch(roles=roles)))
L.check(ran and "started" in outs[0], "the tap started a dispatch pass")
L.check(L.api("GET", "/tasks/" + task)["state"] in ("claimed", "done"), "the reply task was picked up")
pid = L.run_pid(task)
L.check(L.wait_until(lambda: not L.alive(pid)), "the run ended")
switch("old")
L.check(hw.write_wake(SOCK, "claude", now() + 1), "tap under old: entry written")
_, ran = rl.wake_dispatch(hub, c1, lambda: outs.append(L.dispatch(roles=roles)))
L.check(not ran, "under old a tap starts no pass (the old wake path owns it)")
L.check(not hw.write_wake(os.path.join(L.TMP, "no.sock"), "claude", now()), "hub down: tap returns False, no raise")

# --- 2 72 h, break-glass, switch back --------------------------------
switch("new")
posts = []      # every reply posted to GitHub: (item, body)
outbox = os.path.join(L.TMP, "outbox")


def answered(item):
    return any(i == item for i, _ in posts)


items = []
for h in range(72):
    if h % 3 == 0:
        c = {"id": "c%d" % h, "repo": "o/r", "number": 6}
        t = rl.reply_task(hub, c, now())
        L.check(rl.reply_task(hub, c, now())["id"] == t["id"], "a replay gives the same task")
        items.append((c["id"], t["id"]))
    drafts = [(i, t) for i, t in items if not answered(i)]   # new run reads the thread
    if h == 30:
        switch("old")                                      # break-glass mid-flight
    if h == 48:
        switch("new")                                      # switch back
    if not rl.cutover.is_new("replies"):                   # old path's tick
        for i, _ in items:
            if not answered(i):
                posts.append((i, "old reply to " + i))
    for i, t in drafts:
        for _ in range(2):                                 # a retry after a crash
            rl.send_reply(outbox, t, "reply", "reply to " + i,
                          lambda b, i=i: posts.append((i, b)),
                          lambda b: any(p == b for _, p in posts))
    L.advance(3600)

lost = [i for i, _ in items if not answered(i)]
twice = [i for i, _ in items if sum(1 for j, _ in posts if j == i) > 1]
L.check(not lost, "72 h: no reply lost %s" % lost)
L.check(not twice, "72 h: no reply sent twice %s" % twice)
L.check(len(items) == 24 and len(posts) == 24, "24 comments, 24 replies")
L.cleanup()
print("PASS cutover-replies second half")
