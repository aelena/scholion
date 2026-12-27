-- Scholion schema v1. Validated against SQLite with FTS5.
PRAGMA foreign_keys = ON;

CREATE TABLE books (
  book_id      TEXT PRIMARY KEY,          -- derived from sha256
  sha256       TEXT NOT NULL UNIQUE,
  format       TEXT NOT NULL CHECK (format IN ('pdf','epub','mobi','azw3')),
  title        TEXT NOT NULL,
  authors_json TEXT NOT NULL DEFAULT '[]',
  year         INTEGER,
  series       TEXT,
  tags_json    TEXT NOT NULL DEFAULT '[]',
  topics_json  TEXT NOT NULL DEFAULT '[]',
  extra_json   TEXT,                      -- unknown synced fields, preserved
  updated_hlc  TEXT NOT NULL
);

-- Per device, never synced.
CREATE TABLE book_local (
  book_id        TEXT PRIMARY KEY REFERENCES books(book_id) ON DELETE CASCADE,
  local_path     TEXT,                    -- NULL = not downloaded
  position_json  TEXT,
  last_opened_at TEXT
);

CREATE TABLE annotations (
  id                  TEXT PRIMARY KEY,
  book_id             TEXT NOT NULL REFERENCES books(book_id) ON DELETE CASCADE,
  kind                TEXT NOT NULL CHECK (kind IN ('highlight','note','ink')),
  text                TEXT,
  note_md             TEXT,
  llm_enrichment_json TEXT,
  color               TEXT,
  anchor_json         TEXT NOT NULL,
  ink_ref             TEXT,
  needs_review        INTEGER NOT NULL DEFAULT 0,  -- both texts kept after a conflict
  extra_json          TEXT,
  created_at          TEXT NOT NULL,
  updated_hlc         TEXT NOT NULL
);
CREATE INDEX idx_annotations_book ON annotations(book_id);

CREATE TABLE zettels (
  id           TEXT PRIMARY KEY,
  title        TEXT NOT NULL,
  body_md      TEXT NOT NULL DEFAULT '',
  tags_json    TEXT NOT NULL DEFAULT '[]',
  sources_json TEXT NOT NULL DEFAULT '[]',
  links_json   TEXT NOT NULL DEFAULT '[]',
  auto_created INTEGER NOT NULL DEFAULT 0,
  needs_review INTEGER NOT NULL DEFAULT 0,
  extra_json   TEXT,
  created_at   TEXT NOT NULL,
  updated_hlc  TEXT NOT NULL
);

-- Derived from zettels.sources_json and links_json. Rebuildable, never synced.
CREATE TABLE edges (
  src_id   TEXT NOT NULL REFERENCES zettels(id) ON DELETE CASCADE,
  dst_id   TEXT NOT NULL,                 -- annotation or zettel
  relation TEXT NOT NULL CHECK (relation IN
    ('cites','supports','contradicts','extends','example_of','related')),
  PRIMARY KEY (src_id, dst_id, relation)
);
CREATE INDEX idx_edges_dst ON edges(dst_id);

-- Derived, never synced.
CREATE VIRTUAL TABLE search_fts USING fts5(
  entity_type UNINDEXED,                  -- 'book' | 'annotation' | 'zettel'
  entity_id   UNINDEXED,
  title,
  body,
  tokenize = "unicode61 remove_diacritics 2"
);

CREATE TABLE remote_items (
  provider       TEXT NOT NULL,
  logical_path   TEXT NOT NULL,
  remote_file_id TEXT,
  etag           TEXT,
  base_json      TEXT,                    -- last synced version, for merging
  PRIMARY KEY (provider, logical_path)
);

CREATE TABLE sync_state (
  provider          TEXT PRIMARY KEY,
  cursor            TEXT,
  last_full_sync_at TEXT,
  last_sync_at      TEXT
);

CREATE TABLE sync_outbox (
  seq          INTEGER PRIMARY KEY AUTOINCREMENT,
  op_type      TEXT NOT NULL CHECK (op_type IN ('put','delete')),
  logical_path TEXT NOT NULL,
  not_before   TEXT,                      -- undo window and retry backoff
  created_hlc  TEXT NOT NULL,
  attempts     INTEGER NOT NULL DEFAULT 0,
  last_error   TEXT
);

CREATE TABLE tombstones (
  id          TEXT PRIMARY KEY,
  kind        TEXT NOT NULL CHECK (kind IN ('book','annotation','zettel')),
  book_id     TEXT,
  device_id   TEXT NOT NULL,
  deleted_hlc TEXT NOT NULL
);
