-- Hub schema v1 (#1761). One statement per ';' at line end; no BEGIN/COMMIT here:
-- store.py runs each file inside one transaction. Never edit an applied file:
-- add 002-*.sql. Times are integer epoch seconds from the hub clock (rule 5).
CREATE TABLE event (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT NOT NULL,
  at INTEGER NOT NULL,
  agent TEXT NOT NULL,
  data TEXT NOT NULL DEFAULT '{}'
);
CREATE TABLE task (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  state TEXT NOT NULL CHECK (state IN ('ready','claimed','done')),
  created_at INTEGER NOT NULL,
  payload TEXT,
  lease_id TEXT
);
CREATE TABLE lease (
  id TEXT PRIMARY KEY,
  task_id TEXT NOT NULL REFERENCES task(id),
  agent TEXT NOT NULL,
  expires_at INTEGER NOT NULL
);
CREATE UNIQUE INDEX lease_one_per_task ON lease(task_id);
CREATE TABLE deadline (
  id TEXT PRIMARY KEY,
  due_at INTEGER NOT NULL,
  state TEXT NOT NULL CHECK (state IN ('pending','fired')),
  task_id TEXT,
  note TEXT
);
CREATE TABLE "case" (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  state TEXT NOT NULL CHECK (state IN ('open','closed')),
  opened_at INTEGER NOT NULL,
  text TEXT,
  task_id TEXT,
  resolution TEXT
);
CREATE TABLE message (
  id TEXT PRIMARY KEY,
  from_agent TEXT NOT NULL,
  to_agent TEXT NOT NULL,
  type TEXT NOT NULL,
  body TEXT NOT NULL,
  at INTEGER NOT NULL
);
CREATE INDEX message_to ON message(to_agent);
CREATE TABLE verdict (
  id TEXT PRIMARY KEY,
  sha TEXT NOT NULL,
  verdict TEXT NOT NULL CHECK (verdict IN ('approve','reject')),
  agent TEXT NOT NULL,
  at INTEGER NOT NULL,
  reason TEXT
);
CREATE INDEX verdict_sha ON verdict(sha);
CREATE TABLE journal (
  id TEXT PRIMARY KEY,
  task TEXT NOT NULL,
  type TEXT NOT NULL,
  agent TEXT NOT NULL,
  at INTEGER NOT NULL,
  body TEXT
);
CREATE INDEX journal_task ON journal(task);
CREATE TABLE idempotency (
  agent TEXT NOT NULL,
  key TEXT NOT NULL,
  status INTEGER NOT NULL,
  response TEXT NOT NULL,
  PRIMARY KEY (agent, key)
);
CREATE TABLE counter (
  prefix TEXT PRIMARY KEY,
  n INTEGER NOT NULL
);
