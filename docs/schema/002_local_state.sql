-- Per device, never synced: the device ID and the last clock value handed out.
CREATE TABLE local_state (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- Read from the file on import, so it belongs to the local copy.
ALTER TABLE book_local ADD COLUMN page_count INTEGER;

-- The same table with an index of word beginnings, because search runs while
-- the user types. Nothing had been stored in the first one.
DROP TABLE search_fts;
CREATE VIRTUAL TABLE search_fts USING fts5(
  entity_type UNINDEXED,                  -- 'book' | 'annotation' | 'zettel'
  entity_id   UNINDEXED,
  title,
  body,
  tokenize = "unicode61 remove_diacritics 2",
  prefix = '1 2 3'
);
