-- Highlights that the user does not want suggested for a theme again. Per
-- device, never synced: see docs/decisions/graph-of-ideas.md.
CREATE TABLE dismissed_suggestions (
  annotation_id TEXT NOT NULL,
  zettel_id     TEXT NOT NULL,
  PRIMARY KEY (annotation_id, zettel_id)
) WITHOUT ROWID;
