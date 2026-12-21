-- v3 pain responder (#1779): case states and owner.
-- SQLite cannot change a CHECK, so rebuild the table.
CREATE TABLE case_v3 (
  id TEXT PRIMARY KEY,
  kind TEXT NOT NULL,
  state TEXT NOT NULL CHECK (state IN ('open','runbook','verifying','diagnosing','escalated','closed')),
  opened_at INTEGER NOT NULL,
  text TEXT,
  task_id TEXT,
  resolution TEXT,
  fingerprint TEXT,
  source TEXT,
  severity INTEGER,
  signal_count INTEGER NOT NULL DEFAULT 1,
  subjects TEXT NOT NULL DEFAULT '[]',
  first_ts INTEGER,
  last_ts INTEGER,
  attempts INTEGER NOT NULL DEFAULT 0,
  owner TEXT,
  runbook TEXT,
  deadline INTEGER
);
INSERT INTO case_v3(id, kind, state, opened_at, text, task_id, resolution, fingerprint, source, severity, signal_count, subjects, first_ts, last_ts, attempts) SELECT id, kind, state, opened_at, text, task_id, resolution, fingerprint, source, severity, signal_count, subjects, first_ts, last_ts, attempts FROM "case";
DROP TABLE "case";
ALTER TABLE case_v3 RENAME TO "case";
CREATE UNIQUE INDEX case_open_fingerprint ON "case"(fingerprint) WHERE fingerprint IS NOT NULL AND state != 'closed';
