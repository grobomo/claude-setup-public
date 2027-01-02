#!/bin/bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# Lint for #3950: the worker-assignment sense has one word, "assign". A
# retired worker-pin word in a tracked file fails, unless the file or line
# is on the allow list: history (lessons, plans, reports...), the two
# migration files that must name the old names, the pain signals made
# from RCA pages (rca-signals.json, pain-NNNN scenarios), and any line that carries
# the marker "retired-ok" (the code that reads the old names on purpose
# until a follow-up card removes them). "pin" stays right for a hash pin
# (steps files, gsu-file) and the app's card pin (api/pin, #145): those
# words are not on the list below.
# Each hit line starts "FAIL hit: ": run-local-tests keeps only FAIL
# lines, so CI showed no hit at all before (#4852, RCA 0208).
# Env: ROOT=dir to scan (tests plant a word there), default the repo.
D=$(cd "$(dirname "$0")/.." && pwd)
ROOT=${ROOT:-$D}
WORDS='pin-worker|pin_fix|pin-fix|PIN-SAVED|PIN_LABELS_CMD|PIN_LABEL_CMD|pinned_holder|state/PIN|_DIR/PIN|pin-of-|pin_of|PIN_SPARE|PIN_OVERFLOW|read_pins|pin_card|pinned_cards|missing_pins|pinned to #|STATE/PIN|PIN-UNTIL|PIN-IDLE|PIN_IDLE|pin-step|pin_step|PIN-STEP|PIN_STEP|worker_pins|tag_pins|pin_supply|unpinned worker|pinned worker|Pinned worker'
ALLOW='^(wiki/(decisions/|lessons/|lessons\.md|lessons-archive\.md|plans/|rca/|reviews/|reports/|research/|queue/|todo\.md|ideas\.md|releases/)|tests/test_no_retired_assign_words\.sh|tests/test_migrate_assign_names\.sh|tools/migrate-assign-names|tests/pain/rca-signals\.json|modules/pain/rcas\.d/|tests/pain/fixtures/old-rca-maps\.json|tests/harness/scenarios/pain-[0-9])'
cd "$ROOT" || exit 2
if git rev-parse --git-dir >/dev/null 2>&1 && [ -z "${NOGIT:-}" ]; then files=$(git ls-files --cached --others --exclude-standard); else files=$(find . -type f -not -path './.git/*' | sed 's|^\./||'); fi
hits=$(printf '%s\n' "$files" | grep -Ev "$ALLOW" | grep -Ev '^\.wt-' | tr '\n' '\0' | xargs -0 grep -HnIE "$WORDS" 2>/dev/null | grep -v 'retired-ok')
if [ -n "$hits" ]; then echo "FAIL retired worker-pin words (say assign, #3950; or mark the line retired-ok):"; printf '%s\n' "$hits" | head -40 | sed "s/^/FAIL hit: /"; exit 1; fi
echo "PASS no retired worker-pin words"
