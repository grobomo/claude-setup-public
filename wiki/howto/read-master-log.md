# How to read, add to and tune the master log (#2904)
<!-- Index: Read, add to and tune the master log || file, fields, levels, add a part, baseline, kill switch, rotation (part of #1728) -->

The master log is one append-only file of events from every part of the setup. Plan: wiki/plans/master-log.md. Writer: `tools/master-log`. Rules: `modules/pain/master-log-rules/`. Baseline: `tools/master-log-baseline`. Every output below was run on a temp log (`MASTER_LOG_DIR` set to a temp dir), not the live one.

## 1. Where it is, and the line fields

File: `$XDG_STATE_HOME/claude-setup/master-log/master.jsonl` (default `~/.local/state/claude-setup/master-log/master.jsonl`), mode 0600. One JSON object per line:

```
ts      UTC time, ISO 8601
part    who wrote it (jobs, hub)
kind    what happened (job.fail)
level   0-4, see section 8
subject what it is about (a name)
fp      12-char id (part+kind+subj)
msg     short text, cut at 200 chars
ev      file or card, or ""
seq     running number
```

A repeat (same fp inside 10 min) is not written again; later one `kind: repeat` line carries `count` and `of`.

```
$ export MASTER_LOG_DIR=$(mktemp -d)
$ O=$(mktemp -d)
$ R=$MASTER_LOG_DIR/master.jsonl
$ L=tools/master-log
$ A="jobs job.fail 2 nightly"
$ $L add $A "exit 3" run.log
$ cat $MASTER_LOG_DIR/master.jsonl
```

Output (the file has it on one line; wrapped here for the phone):

```
{"ts":"2026-12-25T06:54:15Z",
 "part":"jobs","kind":"job.fail",
 "level":2,"subject":"nightly",
 "fp":"941513638ed2",
 "msg":"exit 3","ev":"run.log",
 "seq":2}
```

## 2. The last 24 h at level 2 and up

No jq on the server; use python3.

```
$ python3 -I - <<'PY'
import json,os,time
F="%Y-%m-%dT%H:%M:%SZ"
t=time.strftime(F,time.gmtime(
    time.time()-86400))
P=os.environ["MASTER_LOG_DIR"]
for l in open(P+"/master.jsonl"):
    o=json.loads(l)
    if o["level"]>=2 and o["ts"]>=t:
        print(o["ts"],o["part"],
              o["kind"],o["level"])
PY
2026-12-25T07:17:41Z jobs job.fail 2
2026-12-25T07:17:41Z hub hub.down 3
```

Older lines are in `master.jsonl.1` and `master.jsonl.N.gz` (use `zcat`).

## 3. Add an event from a script

```
tools/master-log add PART KIND
    LEVEL SUBJECT MSG [EV]
```

Exit 0 on success, 2 on a bad level or wrong argument count (usage goes to stderr). Level 0 is dropped (not written). Level 2+ lines are also copied to the journal (`logger -t master-log`); `MASTER_LOG_JOURNAL=0` turns that off. From Python: load the file and call `add(part, kind, level, subject, msg, ev="")`; it returns `{"written": ..., "act": ...}`.

**Lesson:** a script must never fail because of the log: ignore its exit code, as the log is a side channel.

## 4. Add a part, and a rules file entry

A part is just a name: write events with a new PART and it exists. Without a rule an event is capped at level 1. To let a part reach level 2-4, add `modules/pain/master-log-rules/PART.json` (name is lower case letters, digits, `-`, `_`):

```
{"part":"jobs","rules":[
{"kind":"job.fail","level":2,
 "threshold":{"count":3,
  "window_s":86400,"level":3}},
{"kind":"job.ok","level":1,
 "expected":true}
]}
```

- `kind` is an fnmatch pattern (`job.*`); the first match wins.
- `threshold`: that many events of one fp inside `window_s` raise the level (count >= 2, level above the rule's).
- `expected: true` marks a heartbeat the baseline should see.
- Only a rule can give level 3 or 4. A bad file raises ValueError when loaded.

Check: run `bash tests/test_master_log.sh` and add a test for the new file.

## 5. The baseline (shadow only)

It learns the normal count per hour (last 14 days) and prints what it would flag. It never raises anything.

```
$ B=tools/master-log-baseline
$ N=2025-12-27T00:30:00Z
$ $B build --now $N --out-dir $O $R
baseline jobs: 1 kinds
$ cat $O/baseline/jobs.json
```

Output (wrapped here):

```
{"built": "2025-12-27T00:30:00Z",
 "days": 14,
 "kinds": {"job.ok": {"median": 0,
  "p95": 1, "total": 41}}}
```

(`$R` is the log file, `$O` an output dir, both set in section 1; the sample comes from a log with more history. Default input is the live log.) Then check the last hour:

```
$ N=2025-12-27T07:30:00Z
$ $B check --now $N --out-dir $O $R
would-flag level 1 jobs job.new:
  new kind
would-flag level 2 jobs job.ok:
  rate spike (7 in 1 h, p95 1)
```

New flags are also appended to `$O/shadow.jsonl`:

```
{"capped": false,
 "kind": "job.new", "level": 1,
 "mode": "shadow", "part": "jobs",
 "raised": 1,
 "ts": "2025-12-27T07:30:00Z",
 "why": "new kind"}
```

Flags: new kind -> 1; hourly count above 3x p95 and at least 5 -> 2; an expected kind unseen for 2 h -> 2. Give expected kinds in a file of `PART KIND` lines:

```
$ echo "jobs job.ok" > exp
$ N=2030-01-01T00:00:00Z
$ X="--expected exp --out-dir $O"
$ $B check $X --now $N $R
would-flag level 2 jobs job.ok:
  gone quiet (2 h)
```

Tuning: too many flags -> raise the rule level or drop the `expected` mark; the tool caps level-2 flags at 5 per part per day, then notes "baseline noisy". The constants are at the top of the tool (`SPIKE_X`, `SPIKE_MIN`, `QUIET_H`, `DAILY_CAP`). Learning skips level 2+ lines, so a fault is not learned as normal. Read shadow.jsonl for a week before trusting it.

## 6. Kill switch

`MASTER_LOG_OFF=1` keeps writing the log but stops all action: `add()` reports `act: False`, so no pain or card step runs.

```
$ export MASTER_LOG_OFF=1
$ $L add hub hub.down 3 box "off"
$ echo $?
0
$ python3 -I - <<'PY'
import importlib.machinery as m
import importlib.util as u
f="tools/master-log"
l=m.SourceFileLoader("ml",f)
s=u.spec_from_loader("ml",l)
x=u.module_from_spec(s)
l.exec_module(x)
print(x.add("hub","hub.down",3,"b","o"))
PY
{'written': True, 'act': False,
 'seq': 4}
$ unset MASTER_LOG_OFF
```

The line is in the log (level 3) with no action taken.

## 7. Rotation and how to check it

The live file rotates when it passes 10 MB. Copies: `master.jsonl.1` (plain), `.2` to `.10` (gzip). Copies older than 30 days go; the 10-copy cap never deletes a copy younger than 7 days. Test knob: `MASTER_LOG_MAX_BYTES`.

```
$ export MASTER_LOG_MAX_BYTES=100
$ $L add jobs job.ok 1 other rot1
$ $L add jobs job.ok 1 other2 rot2
$ ls $MASTER_LOG_DIR
master.jsonl.1  master.jsonl.2.gz
master.lock  master.state
```

Check on the live host: `ls -l ~/.local/state/claude-setup/master-log/` (live file under 10 MB, at most 10 copies).

## 8. Levels

```
0  dropped, not written
1  written only (note)
2  written; pain-low, journal copy
3  written; pain-high, journal copy
4  written; pain-critical, journal
```

Levels 2-4 go to `tools/pain-raise`; the pain responder owns cases and cards. A rule sets the level; with no rule the level is at most 1. Events marked `origin=masterlog` are capped at 1 (no feedback loop).
