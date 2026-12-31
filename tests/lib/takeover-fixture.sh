# shellcheck shell=bash
# Shared fixture for the takeover-job-text tests (#4654): writes
# review files into $REVIEW_DIR. Sourced, not run.
mk_reviews() {
  mkdir -p "$REVIEW_DIR"
  cat > "$REVIEW_DIR/pr-4045-3c3f448aaaaa-11111111.md" <<'R'
[auto-review] changes (PR 4045, head 3c3f448)

Machine checks (grade-worker-pr):
    grade 9/10: stat FAIL

Fixes:
1. Explain the red CI at d578ecf in the body.
2. Run tools/grade-worker-pr --fix-stat on the body.
3. Add tests/test_schema.sh to the Tests section.

Earlier findings still open:
    E1 open: not shown resolved
R
  cat > "$REVIEW_DIR/pr-77-abcdef123456-22222222.md" <<'R'
[auto-review] no-blocking-findings (PR 77, head abcdef1)

Machine checks (grade-worker-pr):
    grade 10/10
R
}
