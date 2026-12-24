-- v7 (#2725): read state for messages. NULL = unread; set once by POST /messages/{id}/read.
ALTER TABLE message ADD COLUMN read_at INTEGER;
