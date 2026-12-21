-- v5 (#1943): optional task hold reason; NULL = not held.
ALTER TABLE task ADD COLUMN hold TEXT;
