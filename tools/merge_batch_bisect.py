"""merge_batch_bisect: what to do after a batch's CI result (#1467,
Design step 7 of wiki/plans/batch-merge-train.md). Pure logic: no git,
no gh; the caller builds, tests and merges.

State: {"queue": [[PR, ...], ...], "depth": [d, ...], "cap": C}.
queue[0] is the group to build and test next (in train order).

  start(prs)            -> state; cap = floor(log2(k)) + 1 rounds
  step(state, green)    -> (action, prs, state) for the result of
                           queue[0]:
    green              -> ("merge", group): merge each in order
    red, one PR        -> ("send_back", [n]): the CI-fail path
    red, several PRs   -> ("split", group): halves go to the front
    red, depth at cap  -> ("give_up", group): back to the serial path
  next_group(state)     -> queue[0] or None when done

Halves keep train order, so a green first half merges before the
second half is built on the new main (bors-style bisect).
"""


def start(prs):
    prs = [int(n) for n in prs]
    return {"queue": [prs] if prs else [], "depth": [0] if prs else [],
            "cap": max(1, len(prs)).bit_length()}


def next_group(state):
    return state["queue"][0] if state["queue"] else None


def step(state, green):
    q, d = list(state["queue"]), list(state["depth"])
    if not q:
        raise ValueError("bisect: nothing to step")
    group, depth = q.pop(0), d.pop(0)
    new = {"queue": q, "depth": d, "cap": state["cap"]}
    if green:
        return "merge", group, new
    if len(group) == 1:
        return "send_back", group, new
    if depth >= state["cap"]:
        return "give_up", group, new
    h = (len(group) + 1) // 2
    new["queue"] = [group[:h], group[h:]] + q
    new["depth"] = [depth + 1, depth + 1] + d
    return "split", group, new
