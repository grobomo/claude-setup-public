"""merge_batch_sweep: the merge sweep's batch step (#1496, phase 3b of
wiki/plans/batch-merge-train.md, Design steps 1-7).

tick(ctx, cands) runs once per sweep. cands = PR numbers (oldest first)
that are approved, green, clean and behind main. Two or more with no
saved state: build one batch (tools/build-merge-batch --push), wait for
its CI, then merge by hand-merge-pr N --batch TOKEN. A red batch goes to
merge_batch_bisect.step; state is STATE_DIR/merge-batch/bisect.json
(atomic write, #1102): {queue, depth, cap, token, draft}. One tick does
one step and never waits for CI.

Returns the set of PR numbers the sweep must leave alone this tick.
Stops: merge-batch/STOP (hand-merge-pr writes it) or no state and fewer
than 2 candidates -> nothing, the one-at-a-time refresh slot (#1357)
runs. give_up and any failed step drop the state: serial path.

ctx (duck-typed, so tests can fake it): state_dir, call(cmd, *args) ->
(rc, out), build_cmd, hand_cmd, gh, repo, main() -> sha, open_prs ->
set of str, ci(n) -> "pending"|"green"|"red"|None, merged(n) after a
merge, send_back(n, text), log(msg), dry, hold() lock context manager,
overlap(old, new, files) -> True/False/None (None: compare unreadable).
"""
import contextlib
import json
import os
import sys

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import atomic_write  # noqa: E402
import merge_batch_bisect as bisect  # noqa: E402
import merge_priority  # noqa: E402

MAX_BATCH = 4


def _dir(ctx):
    return os.path.join(ctx.state_dir, "merge-batch")


def _path(ctx):
    return os.path.join(_dir(ctx), "bisect.json")


def load(ctx):
    try:
        with open(_path(ctx), encoding="utf-8") as f:
            st = json.load(f)
        ok = isinstance(st.get("queue"), list) and isinstance(
            st.get("depth"), list) and len(st["queue"]) == len(st["depth"])
        return st if ok else None
    except (OSError, ValueError, AttributeError):
        return None


def save(ctx, st):
    if ctx.dry:
        return
    os.makedirs(_dir(ctx), mode=0o700, exist_ok=True)
    if st is None:
        try:
            os.unlink(_path(ctx))
        except OSError:
            pass
        merge_priority.clear(ctx.state_dir)  # #1549: the batch is over
        return
    atomic_write.write_atomic(_path(ctx), json.dumps(st, indent=1))


def _close_draft(ctx, st):
    if st.get("draft") and not ctx.dry:
        ctx.call(ctx.gh, "pr", "close", st["draft"], "-R", ctx.repo,
                 "--delete-branch")
    st["draft"], st["token"] = None, None


def _in_flight(st):
    return {str(n) for g in st["queue"] for n in g}


def _prune(ctx, st):
    """Drop PRs no longer open (merged, closed) from the queue."""
    q, d = [], []
    for g, dep in zip(st["queue"], st["depth"]):
        g = [n for n in g if str(n) in ctx.open_prs]
        if g:
            q.append(g)
            d.append(dep)
    st["queue"], st["depth"] = q, d


def _build(ctx, st):
    group = bisect.next_group(st)
    rc, out = ctx.call(ctx.build_cmd, "--push", "--max", MAX_BATCH, *group)
    lines = out.strip().splitlines()
    tok = lines[-1] if lines else ""
    if rc or not tok.endswith(".json") or not os.path.exists(tok):
        why = getattr(ctx, "last_err", "")  # #1511: name the failure
        ctx.log(f"batch: build failed or empty (rc {rc}); serial path"
                + (f": {why}" if why else ""))
        return False
    with open(tok, encoding="utf-8") as f:
        t = json.load(f)
    kept = [int(p["n"]) for p in t["prs"]]
    if len(kept) < len(group):
        ctx.log(f"batch: {sorted(set(group) - set(kept))} dropped (conflict),"
                " they take the serial path")
    st["queue"][0] = kept
    st["token"], st["draft"] = tok, t.get("pr")
    ctx.log(f"batch: built {kept} on {str(t['base'])[:12]}, waiting for CI")
    return True


def _merge_group(ctx, st, group):
    for n in group:
        if str(n) not in ctx.open_prs:
            continue
        rc, out = ctx.call(ctx.hand_cmd, n, "--batch", st["token"])
        if rc:
            # #1585: say why (stderr's last line, else stdout's)
            last = (out or "").strip().splitlines()[-1:]
            why = getattr(ctx, "last_err", "") or (last[0][:200] if last else "")
            ctx.log(f"batch: merge of PR {n} refused (rc {rc}); serial path"
                    + (f": {why}" if why else ""))
            return False
        ctx.log(f"batch: PR {n} merged in train order")
        ctx.merged(n)
    return True


def tick(ctx, cands):
    if os.path.exists(os.path.join(_dir(ctx), "STOP")):
        ctx.log("batch: merge-batch/STOP set, no batch")
        return set()
    if not ctx.dry:
        merge_priority.read(ctx.state_dir, log=ctx.log)  # drops an old one
    st = load(ctx)
    if st is None:
        if len(cands) < 2:
            return set()
        st = bisect.start(cands[:MAX_BATCH])
        st["token"] = st["draft"] = None
    _prune(ctx, st)
    group = bisect.next_group(st)
    if group is None:
        save(ctx, None)
        return set()
    with contextlib.ExitStack() as stack:  # one merger at a time (#1363)
        if not stack.enter_context(ctx.hold()):
            ctx.log("batch: merge lock busy, next tick")
            return _in_flight(st)
        # hand-merge-pr takes the same flock in its own process, so the
        # sweep must let go before it calls it (else it waits 600 s).
        return _step(ctx, st, group, stack.close)


def _batch_files(ctx, draft):
    """Files the batch draft changes, or None when unreadable (#1529)."""
    rc, out = ctx.call(ctx.gh, "api", "--paginate", "-X", "GET",
                       f"repos/{ctx.repo}/pulls/{draft}/files",
                       "--jq", ".[].filename")
    files = set(out.split()) if rc == 0 else set()
    return files or None


def _wait_disjoint(ctx, st, old):
    """#1529: main moved while the batch CI is still pending, and the new
    commits touch none of the batch's files: keep the draft and wait. At
    green the stale build is rebuilt as before (the tree gate of
    hand-merge-pr --batch is unchanged on purpose). Overlap, unreadable
    compare or unreadable/finished CI: False, the caller rebuilds."""
    if not old or not st.get("draft") or ctx.ci(st["draft"]) != "pending":
        return False
    files = _batch_files(ctx, st["draft"])
    if files is None or ctx.overlap(old, ctx.main(), files) is not False:
        return False
    ctx.log("batch: main moved but disjoint from the batch, CI pending: wait")
    return True


def _count_rebuild(ctx, st, group):
    """#1549: count rebuilds of the same PR set; at the third, write
    PRIORITY (files of the draft about to be closed) so serial merges
    stop moving main under the batch. A new set restarts the count."""
    cur = sorted(int(n) for n in group)
    r = st.get("rebuilds") or {}
    n = r.get("n", 0) + 1 if r.get("set") == cur else 1
    st["rebuilds"] = {"set": cur, "n": n}
    if n < merge_priority.REBUILDS or not st.get("draft"):
        return
    if merge_priority.read(ctx.state_dir):
        return  # already held
    files = _batch_files(ctx, st["draft"])
    if files is None:
        ctx.log("batch: 3rd rebuild but draft files unreadable, no priority")
        return
    merge_priority.write(ctx.state_dir, cur, files)
    ctx.log(f"batch: rebuilt {n} times, PRIORITY hold for {cur}: serial"
            " merges of overlapping PRs wait")


def _giveup(ctx, st):
    _close_draft(ctx, st)
    save(ctx, None)
    return set()


def _step(ctx, st, group, release=lambda: None):
    if ctx.dry:
        ctx.log(f"batch: would build/step {group}")
        return _in_flight(st)
    if st.get("token"):
        try:
            with open(st["token"], encoding="utf-8") as f:
                base = json.load(f)["base"]
        except (OSError, ValueError, KeyError):
            base = None
        if base != ctx.main():  # main moved: the build is stale
            if _wait_disjoint(ctx, st, base):
                return _in_flight(st)
            _count_rebuild(ctx, st, group)
            ctx.log("batch: main moved, rebuilding")
            _close_draft(ctx, st)
    if not st.get("token"):
        if len(group) < 1 or not _build(ctx, st):
            return _giveup(ctx, st)
        save(ctx, st)
        return _in_flight(st)
    res = ctx.ci(st["draft"])
    if res in (None, "pending"):
        ctx.log("batch: CI of the batch still running" if res else
                "batch: cannot read batch CI, next tick")
        return _in_flight(st)
    action, grp, new = bisect.step(st, res == "green")
    merge_priority.clear(ctx.state_dir)  # #1549: the batch has an outcome
    new["token"], new["draft"] = st["token"], st["draft"]
    ctx.log(f"batch: CI {res} for {grp}: {action}")
    if action == "merge":
        release()
        ok = _merge_group(ctx, new, grp)
        _close_draft(ctx, new)
        if not ok:
            return _giveup(ctx, new)
    elif action == "send_back":
        _close_draft(ctx, new)
        ctx.send_back(grp[0], "Batch CI failed for this PR alone on the"
                      " newest main. Fix the failure and push.")
    elif action == "give_up":
        return _giveup(ctx, new)
    else:  # split: the halves need new builds
        _close_draft(ctx, new)
    save(ctx, new if new["queue"] else None)
    return _in_flight(new)
