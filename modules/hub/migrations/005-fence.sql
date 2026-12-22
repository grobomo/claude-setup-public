-- v6 (#2069): epoch fence (wiki/plans/rebuild-phase-8.md section 2).
-- One row: the hub's epoch and role. Only a primary takes writes; Store.write checks it.
-- Applied once by the runner (schema_version), so the ALTER needs no guard.
CREATE TABLE IF NOT EXISTS fence (
  id INTEGER PRIMARY KEY CHECK (id = 1),
  epoch INTEGER NOT NULL DEFAULT 0 CHECK (epoch >= 0),
  role TEXT NOT NULL DEFAULT 'primary' CHECK (role IN ('primary', 'standby', 'fenced')),
  since TEXT NOT NULL DEFAULT ''
);
INSERT OR IGNORE INTO fence(id, epoch, role, since) VALUES (1, 0, 'primary', '');
ALTER TABLE event ADD COLUMN epoch INTEGER NOT NULL DEFAULT 0;
