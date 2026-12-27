-- The strokes of an ink annotation, gzipped as in the synced file. They are in
-- the database so that a stroke and its annotation are written together, and a
-- crash can never leave one without the other. Synced as ink_ref.
CREATE TABLE ink (
  annotation_id TEXT PRIMARY KEY REFERENCES annotations(id) ON DELETE CASCADE,
  payload       BLOB NOT NULL
);
