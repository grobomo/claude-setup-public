#!/bin/bash
# Tests for modules/pain/producers/{bad-post,duplicate-post,unchecked-push,
# worker-pr-stale} (#2297): a fake gh on PATH serves canned JSON; each
# producer's stdout is piped into its sensor. Also proves full comment
# bodies are dropped.
cd "$(dirname "$0")/.." || exit 1
P=modules/pain/producers
S=modules/pain/sensors
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
cat > "$T/bin/gh" <<'GH'
#!/bin/bash
# fake gh: logs args; FAKE_GH_FAIL=1 fails; picks a file by the call
echo "$*" >> "$FAKE_GH_LOG"
[ "$FAKE_GH_FAIL" = 1 ] && { echo boom >&2; exit 4; }
case "$*" in
*issues/comments*) cat "$FAKE/comments.json" ;;
*commits*) cat "$FAKE/commits.json" ;;
run\ list*) cat "$FAKE/runs.json" ;;
pr\ list*) cat "$FAKE/prs.json" ;;
*) exit 9 ;;
esac
GH
chmod +x "$T/bin/gh"
export PATH="$T/bin:$PATH" FAKE_GH_LOG="$T/log" FAKE="$T"
fail=0
ck() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: got $2 want $3"; fail=1; fi; }
run() { # producer envvar -> "producer-exit sensor-exit"
  "$P/$1" > "$T/out" 2>/dev/null; local p=$?
  env "$2=$T/out" python3 -I "$S/$1" >/dev/null 2>&1; echo "$p $?"
}
cm() { # id issue created body -> one gh comment
  python3 -I -c 'import json,sys; print(json.dumps({"id": int(sys.argv[1]),
  "issue_url": "https://api.example/repos/o/r/issues/" + sys.argv[2],
  "created_at": sys.argv[3], "body": sys.argv[4], "user": {"login": "u"}}))' "$@"
}
SECRET="private-user-words-$$"
LONG="[claude] $SECRET $(printf 'All good here and the work is done. %.0s' 1 2 3 4 5) end."
comments() { printf '[%s]\n' "$(IFS=,; echo "$*")" > "$T/comments.json"; }

# bad-post: healthy thread (user ask, long finished claude reply)
comments "$(cm 2 7 2026-12-22T10:01:00Z "$LONG")" \
  "$(cm 1 7 2026-12-22T10:00:00Z "please do it $SECRET")"
ck "bad-post healthy" "$(run bad-post PAIN_COMMENTS_FILE)" "0 0"
ck "bad-post oldest first" "$(python3 -I -c 'import json,sys; print([c["id"] for c in json.load(open(sys.argv[1]))])' "$T/out")" "[1, 2]"
ck "bad-post drops user body" "$(grep -c "please do it" "$T/out")" "0"
ck "bad-post drops long body" "$(grep -c "$SECRET" "$T/out")" "0"
ck "bad-post keeps the tail" "$(grep -c "work is done.  end\." "$T/out")" "1"
# each rule still fires through the slimmed body
for b in "[claude] see --react up" "[claude] reply" "[L3 claude2] $(printf 'word %.0s' $(seq 30))and then"; do
  comments "$(cm 3 8 2026-12-22T10:00:00Z "$b")"
  ck "bad-post pain: ${b:0:24}" "$(run bad-post PAIN_COMMENTS_FILE)" "0 1"
done
CAP="[claude] $(head -c 9000 /dev/zero | tr '\0' a)"; CAP="${CAP:0:8999}."
comments "$(cm 4 8 2026-12-22T10:00:00Z "$CAP")"
ck "bad-post pain: size cap" "$(run bad-post PAIN_COMMENTS_FILE)" "0 1"
ck "bad-post cap body is short" "$(( $(wc -c < "$T/out") < 400 ))" "1"
# 0017: ask, then a plain claude note, no user between
comments "$(cm 5 9 2026-12-22T10:00:00Z "[claude] ok? <!-- ask: x -->")" \
  "$(cm 6 9 2026-12-22T10:01:00Z "[claude] note")"
ck "bad-post pain: note after ask" "$(run bad-post PAIN_COMMENTS_FILE)" "0 1"
# a user comment that looks bad is not a claude post
comments "$(cm 7 9 2026-12-22T10:00:00Z "reply")"
ck "bad-post user not judged" "$(run bad-post PAIN_COMMENTS_FILE)" "0 0"

# duplicate-post
comments "$(cm 1 7 2026-12-22T10:00:00Z "$LONG")" "$(cm 2 8 2026-12-22T10:01:00Z "$LONG")" \
  "$(cm 3 7 2026-12-22T10:02:00Z "same $SECRET")" "$(cm 4 7 2026-12-22T10:03:00Z "same $SECRET")"
ck "dup healthy (other issue, user)" "$(run duplicate-post PAIN_POSTS_FILE)" "0 0"
ck "dup drops bodies" "$(grep -c -e "$SECRET" -e "end\." "$T/out")" "0"
ck "dup keeps claude only" "$(grep -o '"step"' "$T/out" | wc -l)" "2"
comments "$(cm 1 7 2026-12-22T10:00:00Z "$LONG")" "$(cm 2 7 2026-12-22T10:01:00Z "$LONG")"
ck "dup pain" "$(run duplicate-post PAIN_POSTS_FILE)" "0 1"

# unchecked-push
old=2026-12-01T00:00:00Z; new=$(date -u +%Y-%m-%dT%H:%M:%SZ)
co() { printf '{"sha":"%s","commit":{"committer":{"date":"%s"}}}' "$1" "$2"; }
ru() { printf '{"headSha":"%s","status":"%s","conclusion":"%s"}' "$@"; }
echo "[$(co aaa $old),$(co bbb "$new")]" > "$T/commits.json"
echo "[$(ru aaa completed success),$(ru aaa completed success)]" > "$T/runs.json"
ck "push healthy (new push in grace)" "$(run unchecked-push PAIN_PUSHES_FILE)" "0 0"
echo "[$(ru aaa completed success),$(ru aaa completed failure)]" > "$T/runs.json"
ck "push pain: one run failed" "$(run unchecked-push PAIN_PUSHES_FILE)" "0 1"
echo "[$(ru bbb completed success)]" > "$T/runs.json"
ck "push pain: no run" "$(run unchecked-push PAIN_PUSHES_FILE)" "0 1"
echo "[$(ru aaa in_progress '')]" > "$T/runs.json"
ck "push pain: not finished" "$(run unchecked-push PAIN_PUSHES_FILE)" "0 1"

# worker-pr-stale
pr() { printf '{"number":%s,"createdAt":"%s","isDraft":%s,"labels":[],"headRefName":"%s"}' "$@"; }
echo "[$(pr 1 $old false claude/x),$(pr 2 $old true claude2/y),$(pr 3 "$new" false claude3/z)]" > "$T/prs.json"
ck "pr healthy (manager, draft, new)" "$(run worker-pr-stale PAIN_PRS_FILE)" "0 0"
ck "pr keeps workers only" "$(grep -o '"number"' "$T/out" | wc -l)" "2"
echo "[$(pr 4 $old false claude5/w)]" > "$T/prs.json"
ck "pr pain" "$(run worker-pr-stale PAIN_PRS_FILE)" "0 1"

# gh error -> non-zero and silent; bad json; timeout
for p in bad-post duplicate-post unchecked-push worker-pr-stale; do
  out=$(FAKE_GH_FAIL=1 "$P/$p" 2>/dev/null) && r=n || r=y
  ck "$p gh error nonzero" "$r" "y"; ck "$p gh error silent" "$out" ""
done
echo notjson > "$T/comments.json"; echo notjson > "$T/prs.json"
for p in bad-post duplicate-post worker-pr-stale; do
  "$P/$p" >/dev/null 2>&1 && r=n || r=y; ck "$p bad json nonzero" "$r" "y"
done
printf '#!/bin/bash\nsleep 5\n' > "$T/bin/gh"
PAIN_GH_TIMEOUT=1 "$P/unchecked-push" >/dev/null 2>&1 && r=n || r=y; ck "timeout nonzero" "$r" "y"
exit $fail
