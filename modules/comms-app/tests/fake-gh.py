#!/usr/bin/env python3
# Fake gh for comms-app tests and screenshots: canned GitHub API
# answers for repo o/r. Writes (-X, --input) go to $POSTED.
import json, re, os, sys
a = sys.argv[2:]
if "--input" in a and "/contents/" not in a[a.index("-X") + 2]:  # #207
    d = json.load(sys.stdin)
    a = a + [f"{k}[]={x}" for k, v in d.items() if isinstance(v, list) for x in v] \
        + [f"{k}={v}" for k, v in d.items() if not isinstance(v, list)]
if "--input" in a and "/contents/" in a[a.index("-X") + 2]:  # #80: sketch upload (JSON on stdin)
    if os.path.exists(os.environ.get("GH_NEW", "") + "_slowput"):  # #342: overlap = conflict, like GitHub
        busy = os.environ["GH_NEW"] + "_putbusy"
        try:
            os.close(os.open(busy, os.O_CREAT | os.O_EXCL))
        except FileExistsError:
            print("gh: is at abc but expected def (HTTP 409)", file=sys.stderr); sys.exit(1)
        import time; time.sleep(0.5); os.remove(busy)
    open(os.environ["POSTED"], "a").write(json.dumps({"args": a, "in": json.load(sys.stdin)}) + "\n")
    print(json.dumps({"content": {"html_url": "https://github.com/p/q/blob/main/" + a[a.index("-X") + 2].split("/contents/")[1]}})); sys.exit(0)
if "-X" in a:
    open(os.environ["POSTED"], "a").write(json.dumps(a) + "\n")
    if "-i" in a:  # #247: create reaction; "+1" is already mine
        old = "content=+1" in a
        print(("HTTP/2.0 200 OK" if old else "HTTP/2.0 201 Created") + "\r\nX-A: b\r\n\r\n"
              + json.dumps({"id": 55 if old else 56})); sys.exit(0)
    if "issue_field_values[][value]=P4" in a: sys.exit(1)  # #134: field write fails
    if os.path.exists(os.environ.get("GH_NEW", "") + "_fieldfail") and "issue_field_values[][value]=P0" in a:
        sys.exit(1)  # #282: Focus, priority write fails
    if os.path.exists(os.environ.get("GH_NEW", "") + "_p1fail") and "issue_field_values[][value]=P1" in a:
        sys.exit(1)  # #383: End P0, priority write fails
    print('{"number": 99}' if a[a.index("-X") + 2] == "repos/o/r/issues" else "{}"); sys.exit(0)
p = a[0]
if os.environ.get("GH_CALLS"):  # #86: lets tests count GitHub reads (cache)
    open(os.environ["GH_CALLS"], "a").write(p.split("?")[0] + "\n")
if p.startswith("repos/p/q/contents/files/"):  # #774: a stored file
    import base64
    print(json.dumps({"content": base64.b64encode(b"%PDF-1.4 fake" if p.endswith(".pdf") else b"hello text\n").decode(), "sha": "abc123"}))
elif p.startswith("repos/p/q/contents/images/"):  # #125: picture
    import base64, struct, zlib  # real 80x60 PNG (blue): screenshot 12
    def ch(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    raw = b"".join(b"\0" + b"\x30\x60\xc0" * 80 for _ in range(60))
    png = b"\x89PNG\r\n\x1a\n" + ch(b"IHDR", struct.pack(">IIBBBBB", 80, 60, 8, 2, 0, 0, 0)) \
        + ch(b"IDAT", zlib.compress(raw)) + ch(b"IEND", b"")
    print(json.dumps({"content": base64.b64encode(png).decode(), "sha": "abc123"}))
elif p == "repos/o/alerts/issues/1" or p == "repos/o/alerts/issues/2":  # #1047: comment counts
    print(json.dumps({"comments": 60 if p.endswith("/1") else 1}))
elif p.startswith("repos/o/alerts/issues/1/comments"):  # #1047: 60 comments, 50 a page, oldest first
    pg = int((re.search(r"[?&]page=(\d+)", p) or [0, 1])[1])
    cs = [{"body": "SSH login <b>x</b> %d\nsecond line" % i, "created_at": "2026-12-01T10:%02d:00Z" % i,
           "html_url": "https://github.com/o/alerts/issues/1#issuecomment-%d" % (100 + i)} for i in range(60)]
    print(json.dumps(cs[(pg - 1) * 50:pg * 50]))
elif p.startswith("repos/o/alerts/issues/2/comments"):
    print(json.dumps([{"body": "VPN login", "created_at": "2026-12-03T10:00:00Z",
                       "html_url": "https://github.com/o/alerts/issues/2#issuecomment-900"}]))
elif p.startswith("repos/o/r/issues?state=closed"):  # #161
    print(json.dumps([{"number": 9, "title": "shipped thing", "state": "closed", "labels": [],
                       "updated_at": "2026-01-05T00:00:00Z", "body": "Walrus done"},
                      {"number": 8, "title": "closed PR", "state": "closed", "labels": [],
                       "updated_at": "2026-01-05T00:00:00Z", "pull_request": {}}]))
elif p.startswith("repos/o/r/issues?"):
    # #149: GH_NEW file present -> add issue 5 (Queued, P3, no comments)
    extra = ([{"number": 5, "title": "brand new", "labels": [{"name": "P4"}], "comments": 0,
               "updated_at": "2025-12-01T00:00:00Z"},
              {"number": 6, "title": "new verify", "labels": [], "comments": 0,
               "updated_at": "2026-01-01T00:00:00Z"}]
             if os.path.exists(os.environ.get("GH_NEW", "/nonexistent")) else [])
    # #398: GH_NEW_bodyask -> by-claude cards (fake issue ids 9000+n):
    # 14 body ask, no comments; 15 body ask answered by a comment;
    # 16 body ask, 2 comments outside the window; 17 no ask
    if os.path.exists(os.environ.get("GH_NEW", "") + "_bodyask"):
        bc = lambda n, c, b: {"number": n, "id": 9000 + n, "title": "claude card %d" % n,
                              "labels": [{"name": "by-claude"}], "comments": c, "body": b,
                              "updated_at": "2026-01-01T00:00:00Z"}
        extra += [bc(14, 0, "Proposal\n<!-- ask: yes | no -->"),
                  bc(15, 1, "Proposal\n<!-- ask: yes | no -->"),
                  bc(16, 2, "Proposal\n<!-- ask: yes | no -->"),
                  bc(17, 0, "Just a task, no question")]
    # #5117: GH_NEW_threeasks -> cards 20, 21 hold a body ask (no comments), so the
    # Open asks page shows 3 asks with card 4
    if os.path.exists(os.environ.get("GH_NEW", "") + "_threeasks"):
        extra += [{"number": n, "id": 9000 + n, "title": "claude card %d" % n,
                   "labels": [{"name": "by-claude"}], "comments": 0, "created_at": "2026-01-01T00:0%d:00Z" % n,
                   "body": "Ship card %d now?\n<!-- ask: yes | no -->" % n,
                   "updated_at": "2026-01-01T00:00:00Z"} for n in (20, 21)]
    # #196: GH_MANY file present -> 40 more Queued cards (list scrolls)
    if os.path.exists(os.environ.get("GH_MANY", "/nonexistent")):
        extra += [{"number": 100 + k, "title": "queued card %d" % k, "labels": [],
                   "comments": 0, "updated_at": "2026-01-01T00:00:00Z"} for k in range(40)]
    # #542: GH_MANY_p0 file -> one more Queued P0 card, not in any saved order
    if os.path.exists(os.environ.get("GH_MANY", "/nonexistent") + "_p0"):
        extra += [{"number": 140, "title": "queued P0", "labels": [{"name": "P0"}],
                   "comments": 0, "updated_at": "2026-01-01T00:00:00Z"}]
    print(json.dumps(extra + [
      {"number": 1, "title": "old next", "labels": [{"name": "pinned"}] if os.path.exists(os.environ.get("GH_NEW", "") + "_pin") else [], "comments": 1, "updated_at": "2026-01-01T00:00:00Z",
       "issue_field_values": [{"issue_field_id": 51030419, "issue_field_name": "Priority",
                               "single_select_option": {"name": "P3"}}]},
      {"number": 2, "title": "needs you", "labels": [], "updated_at": "2026-01-02T00:00:00Z"},
      {"number": 3, "title": "a PR", "labels": [], "updated_at": "2026-01-03T00:00:00Z", "pull_request": {}},
      {"number": 4, "title": "P0 next", "labels": [{"name": "P0"}] + ([{"name": "pinned"}] if os.path.exists(os.environ.get("GH_NEW", "") + "_pin4") else []), "updated_at": "2026-01-01T00:00:00Z",
       "body": "Zebra details " + "x" * 3000}]))
elif p.startswith("repos/o/m/issues?"):  # #1701: manager repo; 1 is also in o/r
    print(json.dumps([{"number": n, "title": "manager card %d" % n, "labels": [], "comments": 0,
                       "updated_at": "2026-01-01T00:00:00Z", "body": "m"} for n in (1, 50)]))
elif p in ("repos/o/m/issues/1", "repos/o/m/issues/50"):
    print(json.dumps({"title": "manager card " + p.split("/")[-1], "html_url": "https://github.com/" + p,
                      "created_at": "2026-01-01T00:00:00Z", "body": "manager body"}))
elif p.startswith("repos/o/m/issues/50/comments") or p.startswith("repos/o/m/issues/1/comments"):
    print("[]")
elif p.startswith("repos/o/r/labels"):
    print(json.dumps([{"name": "P2"}, {"name": "project:alpha"}, {"name": "project:beta"}, {"name": "bug"}]))
elif p.startswith("repos/o/r/issues/comments?"):  # newest first
    print(json.dumps([
      {"id": 505, "issue_url": "https://api.github.com/repos/o/r/issues/1", "body": "my answer: yes"},
      {"id": 504, "issue_url": "https://api.github.com/repos/o/r/issues/4", "body": "[claude] which?\n<!-- ask: a|b -->"},
      {"id": 503, "issue_url": "https://api.github.com/repos/o/r/issues/2", "body": "[claude] noted, no question"},
      {"id": 502, "issue_url": "https://api.github.com/repos/o/r/issues/1", "body": "[claude] ok?\n<!-- ask: yes|no -->"},
      {"id": 501, "issue_url": "https://api.github.com/repos/o/r/issues/4", "body": "[claude] older"}]
      + ([{"id": 510, "issue_url": "https://api.github.com/repos/o/r/issues/6", "body": "[claude] Verify: tap it\n<!-- ask: %s -->" % open(os.environ["GH_NEW"] + "_okprob").read().strip()}]
         if os.path.exists(os.environ.get("GH_NEW", "") + "_okprob") else [])
      + ([{"id": 500, "issue_url": "https://api.github.com/repos/o/r/issues/15", "body": "yes"}]
         if os.path.exists(os.environ.get("GH_NEW", "") + "_bodyask") else [])))
elif p.startswith("repos/o/r/issues/comments/"):  # #102: one comment
    cid = p.split("/")[-1]
    one = {"777": "[claude] ok?", "778": "mine", "779": "elsewhere", "780": "[user2] theirs"}
    if cid not in one: sys.exit(1)
    print(json.dumps({"id": int(cid), "body": one[cid], "issue_url":
        "https://api.github.com/repos/o/r/issues/" + ("9" if cid == "779" else "2")}))
elif p == "repos/o/r/issues/2":
    print(json.dumps({"title": "needs you", "labels": [{"name": "pinned"}] if os.path.exists(os.environ.get("GH_NEW", "") + "_pin2") else [], "html_url": "https://github.com/o/r/issues/2", "created_at": "2026-01-01T00:00:00Z", "body": "start"}))
elif p.startswith("repos/o/r/issues/2/comments"):
    cs = [{"created_at": "2026-01-01T0%d:00:00Z" % i, "body": "c%d" % i} for i in range(6)]
    cs.append({"id": 778, "created_at": "2026-01-01T06:30:00Z", "body": "mine",
               "html_url": "https://github.com/o/r/issues/2#issuecomment-778"})
    cs.append({"created_at": "2026-01-01T07:00:00Z", "body": "see #4, o/x#7 and https://example.com/a."})
    cs.append({"id": 777, "created_at": "2026-01-02T00:00:00Z", "body": "[claude] ok?\n<!-- ask: yes|later|no -->",
               "reactions": {"heart": 2, "+1": 1, "total_count": 3}})
    print(json.dumps(cs))
elif p == "repos/o/r/issues/8":  # #124: 150 comments, 2 pages
    print(json.dumps({"title": "long", "labels": [{"name": "P1"}], "html_url": "https://github.com/o/r/issues/8", "created_at": "2026-01-01T00:00:00Z", "body": "start"}))
elif p.startswith("repos/o/r/issues/8/comments"):
    pg = int((re.search(r"[?&]page=(\d+)", p) or [0, 1])[1])
    # #257: ids 8000+i; Claude wrote m6, m16, ... m146 (unread tests)
    cs = [{"id": 8000 + i, "created_at": "2026-01-01T00:00:00Z",
           "body": ("[claude] m%d" if i % 10 == 6 else "m%d") % i} for i in range(150)]
    print(json.dumps(cs[(pg - 1) * 100:pg * 100]))
elif p in ("repos/o/r/issues/1", "repos/o/r/issues/5", "repos/o/r/issues/6", "repos/o/r/issues/7"):  # #101
    print(json.dumps({"title": "two qs", "html_url": "https://github.com/o/r/issues/5", "created_at": "2026-01-01T00:00:00Z", "body": "start"}))
elif p.split("?")[0] in ("repos/o/r/issues/1/comments", "repos/o/r/issues/5/comments", "repos/o/r/issues/6/comments", "repos/o/r/issues/7/comments"):
    n = int(p.split("/")[4])
    cs = [{"created_at": "2026-01-01T01:00:00Z", "body": "[claude] two qs\n1. which?\n<!-- ask: a|b -->\n2. ok?\n<!-- ask: yes|no -->"}]
    cs += [{"created_at": "2026-01-01T0%d:00:00Z" % (2 + i), "body": "ans%d" % i} for i in range(n - 5)]
    print(json.dumps(cs))
elif p == "repos/o/r/issues/12":  # #190: author tags
    print(json.dumps({"title": "tags", "html_url": "https://github.com/o/r/issues/12", "created_at": "2026-01-01T00:00:00Z", "body": "[user2] [user1] hi"}))
elif p.startswith("repos/o/r/issues/4/comments"):  # #5117: the open ask of card 4 (Open asks page)
    print(json.dumps([{"id": 504, "created_at": "2026-01-01T01:00:00Z", "body": "[claude] which?\n<!-- ask: a|b -->"}]))
elif p.split("?")[0] in ("repos/o/r/issues/20/comments", "repos/o/r/issues/21/comments"):  # #5117
    print("[]")
elif p.startswith("repos/o/r/issues/12/comments"):
    print(json.dumps([{"created_at": "2026-01-01T01:00:00Z", "body": "[claude] [user1] q"}, {"created_at": "2026-01-01T02:00:00Z", "body": "old"}, {"created_at": "2026-01-01T03:00:00Z", "body": "[guest] x"}]))
elif p == "repos/o/r/issues/40":  # #213: closed, not on the board
    print(json.dumps({"title": "old done", "state": "closed", "html_url": "https://github.com/o/r/issues/40", "created_at": "2026-01-01T00:00:00Z", "body": "x"}))
elif p.startswith("repos/o/r/issues/40/comments"):
    print("[]")
elif p == "repos/o/r/issues/13":  # #387: Claude's card, label only, no tag
    print(json.dumps({"title": "proposal", "html_url": "https://github.com/o/r/issues/13", "created_at": "2026-01-01T00:00:00Z", "labels": [{"name": "by-claude"}], "body": "Proposal: do X.\n<!-- ask: yes | no -->"}))
elif p.startswith("repos/o/r/issues/13/comments"):
    print("[]")
elif p == "repos/o/r/issues/11":  # #140: Claude's issue, marker first
    print(json.dumps({"title": "mine", "html_url": "https://github.com/o/r/issues/11", "created_at": "2026-01-01T00:00:00Z", "body": "<!-- ask: run | later -->\n[claude] go?"}))
elif p.startswith("repos/o/r/issues/11/comments"):
    print("[]")
elif p == "repos/o/r/issues/10":  # #125: thread with a picture
    print(json.dumps({"title": "picture", "html_url": "https://github.com/o/r/issues/10", "created_at": "2026-01-01T00:00:00Z", "body": "start"}))
elif p.startswith("repos/o/r/issues/10/comments"):
    print(json.dumps([{"created_at": "2026-01-01T01:00:00Z", "body": "see this\n![picture](https://github.com/p/q/blob/main/images/pic-1.png?raw=true)"},
                      {"created_at": "2026-01-01T02:00:00Z", "body": "read https://github.com/o/docs/blob/main/wiki/a.md"}]))
elif p.startswith("repos/o/docs/contents/wiki/"):  # #252: md reader
    import base64
    md = {"a.md": "# Title A\n\nSome **bold** and `code` text\nsame paragraph.\n\n- one\n- [next page](b.md)\n"
                  "- [bad](javascript:alert(1))\n\n```\n<script>x</script>\n```\n\n| a | b |\n|---|---|\n\n"
                  "> quoted\n\n<img src=x onerror=alert(1)>\n",
          "b.md": "## Page B\n\nback to [A](./a.md)\n"}
    k = p.split("/contents/wiki/")[1]
    if k.startswith("dir.md?"): print("[]"); sys.exit(0)  # a directory: list
    if k.split("?")[0] not in md or not k.endswith("?ref=main"): sys.exit(1)
    print(json.dumps({"encoding": "base64", "content": base64.b64encode(md[k.split("?")[0]].encode()).decode()}))
elif p.startswith("repos/o/d/actions/runs?status=waiting"):  # #68
    print(json.dumps({"workflow_runs": [{"name": "deploy-fleet", "html_url": "https://github.com/o/d/actions/runs/9"},
                                        {"name": "evil", "html_url": "javascript:alert(1)"}]}))
else: sys.exit(1)
