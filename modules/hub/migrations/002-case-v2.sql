-- v2 pain catalog (#1763, hub #1766): fingerprint merge.
ALTER TABLE "case" ADD COLUMN fingerprint TEXT;
ALTER TABLE "case" ADD COLUMN source TEXT;
ALTER TABLE "case" ADD COLUMN severity INTEGER;
ALTER TABLE "case" ADD COLUMN signal_count INTEGER NOT NULL DEFAULT 1;
ALTER TABLE "case" ADD COLUMN subjects TEXT NOT NULL DEFAULT '[]';
ALTER TABLE "case" ADD COLUMN first_ts INTEGER;
ALTER TABLE "case" ADD COLUMN last_ts INTEGER;
ALTER TABLE "case" ADD COLUMN attempts INTEGER NOT NULL DEFAULT 0;
-- store rule: one non-closed case per fingerprint
CREATE UNIQUE INDEX case_open_fingerprint ON "case"(fingerprint) WHERE fingerprint IS NOT NULL AND state != 'closed';
