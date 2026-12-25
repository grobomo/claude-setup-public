"""Surprise value for a pain signal (#3087; plan wiki/plans/pain-positive-signals.md
step 7(b), decision 0221, review items 2-4).

Pure functions on numbers. No file or log access: it must not read the rewards
store or the master log, and it does not import holt.py.
"""

MIN_DAYS = 7          # fewer days of history: no surprise is shown
SPREAD_ALPHA = 0.3    # weight of the newest error in the spread


def spread_update(prev_spread, error, lo, hi, alpha=SPREAD_ALPHA):
    """Exponentially weighted mean absolute error, kept inside [lo, hi]."""
    if lo > hi:
        raise ValueError("lo above hi")
    new = alpha * abs(error) + (1 - alpha) * prev_spread
    return max(lo, min(hi, new))


def surprise(actual, holt_expected, trailing_median, spread, days_of_history):
    """(actual - higher of Holt and trailing median) / spread, None if < 7 days.

    The higher bar means a dip then a spike scores lower than Holt alone (review item 2).
    """
    if days_of_history < MIN_DAYS:
        return None
    if spread <= 0:
        raise ValueError("spread must be above 0 (use the config floor)")
    return (actual - max(holt_expected, trailing_median)) / spread


def is_suspect(s, cap):
    """True for a surprise above the cap: shown, but flagged, not praised."""
    return s is not None and s > cap


def format_with_raw(raw, s, label="", cap=None):
    """Raw count first, surprise beside it: 'merged 7 (+1.4)'. Never s alone."""
    head = ("%s %s" % (label, raw)).strip()
    if s is None:
        return head
    tail = "%+.1f" % s
    if cap is not None and is_suspect(s, cap):
        tail += " check the input"
    return "%s (%s)" % (head, tail)
