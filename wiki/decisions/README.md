# Decision records

One file per decision, `NNNN-short-name.md`. Never edit an accepted record to change it; write a new one that supersedes it.

Template:

```
# NNNN: title (#CARD)

Topics: a b
Status: accepted

## Context
## Options
## Choice
## Why
```

`Topics: a b` is required: names from wiki/topics.map (e.g. `workers testing`). CI fails without it (`tools/build-wiki-topics.py --check`).
