-- Per device, never synced: the device ID and the last clock value handed out.
CREATE TABLE local_state (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
);

-- Read from the file on import, so it belongs to the local copy.
ALTER TABLE book_local ADD COLUMN page_count INTEGER;

-- Search runs while the user types, so its index is rebuilt for speed: it knows
-- word beginnings, and a small table says which book each entry belongs to.
-- Derived, never synced. Nothing had been stored in the first version.
DROP TABLE search_fts;
CREATE VIRTUAL TABLE search_fts USING fts5(
  title,
  body,
  tokenize = "unicode61 remove_diacritics 2",
  prefix = '1 2 3'
);
CREATE TABLE search_entries (
  id          INTEGER PRIMARY KEY,        -- rowid in search_fts
  entity_type TEXT NOT NULL CHECK (entity_type IN ('book','annotation','zettel')),
  entity_id   TEXT NOT NULL,
  book_id     TEXT,                       -- NULL for a zettel
  UNIQUE (entity_type, entity_id)
);
