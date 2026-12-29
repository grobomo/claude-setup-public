# Read the per-agent status log for an RCA (#3897)
<!-- Index: Read the per-agent status log for an RCA (#3897) || timeline from status-log/NAME.log -->

Each agent's status steps and task changes are kept as a history (#3896, user #3875), so an RCA (root cause analysis) can see what an agent did and when. Code: `modules/claude/continuous-work/status_log.py`, called by `record-claude-status.py`. Design: wiki/decisions/0268-status-log-rotation.md.

## Where it lives

`STATE_DIR/status-log/NAME.log`. STATE_DIR is the `STATE_DIR` environment variable, else `~/.local/state/claude-setup`. NAME is `CLAUDE_STATUS_NAME`, else the login user name. The directory is mode 700, the files 600. `NAME.lock` beside it is only the write lock; it holds no data.

```
D=~/.local/state/claude-setup
ls -l $D/status-log/
```

## Line format

One line per update: local time with time zone, two spaces, the text (whitespace squeezed to single spaces):

```
2026-12-28 10:00:00 UTC  Reading
2026-12-28 10:00:05 UTC  *** TASK:
 #3896 Writing tests ***
```

(The second line is one line in the file; it is split here for phone width.) A line `*** TASK: TEXT ***` marks a new task line (`tools/doing`); `*** TASK: (none) ***` means the task was cleared. Every other line is a status step. So all lines between two TASK markers belong to the first task.

## Rotated files

Rotation is by size: before a write that would make `NAME.log` larger than 1,000,000 bytes, the files shift up one: `NAME.log.3` -> `.4`, ..., `NAME.log` -> `NAME.log.1`, and a new `NAME.log` starts. At most 5 files: `NAME.log` (newest), then `.1` to `.4` (oldest); the old `.4` is dropped. So for a full history read `.4` first and `NAME.log` last.

## Rebuild a timeline

All files of one agent, oldest first:

```
cd ~/.local/state/claude-setup
cd status-log
N=claude2
F=$(ls -r $N.log.* 2>/dev/null)
cat $F $N.log > /tmp/$N.tl
```

Only the task changes:

```
grep -F '*** TASK:' /tmp/$N.tl
```

One time window (the date and time are the first 19 characters, so text compare works):

```
A='2026-12-28 10:00'
B='2026-12-28 11:00'
awk -v a="$A" -v b="$B" '
 substr($0,1,16)>=a &&
 substr($0,1,16)<b' /tmp/$N.tl
```

Everything done for one card, with the task header:

```
awk '/\*\*\* TASK:/{on=/#3896/}
 on' /tmp/$N.tl
```

Several agents in one timeline (prefix each line with its agent, then sort by time):

```
for f in *.log; do
 n=${f%.log}
 sed "s/^/$n /" $f
done | sort -k2,3 > /tmp/all.tl
```

Gotchas:
- `ls -r` sorts `.1` .. `.4` correctly only while KEEP is 5 or less (one digit). A larger KEEP needs `sort -t. -k3 -rn`.
- The time is local time of the writing process (`%Z` shows the zone); compare agents only when they run with the same TZ.
- The log only has what the hooks recorded: a step that never called the status hook is not there. Use it with the git log and PR times, not alone.
