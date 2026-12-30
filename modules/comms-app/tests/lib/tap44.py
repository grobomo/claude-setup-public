"""tap44.py (#4285): the header icon button tap-target rule (#4274).

Pure (no playwright), so test_header_buttons_tap44.py unit-tests it
and take-screenshots.py applies it to real bounding boxes.
"""
MIN_TAP_PX = 44
HEADER_BUTTONS = ("#new", "#refresh", "#gear", "#chattab")


def small_buttons(boxes):
    """boxes: {id: {"width": w, "height": h} or None (hidden)}.
    Return "ID WxH" for each shown button under MIN_TAP_PX."""
    bad = []
    for bid, b in boxes.items():
        if b is None:
            continue
        if b["width"] < MIN_TAP_PX or b["height"] < MIN_TAP_PX:
            bad.append("%s %.1fx%.1f" % (bid, b["width"], b["height"]))
    return bad
