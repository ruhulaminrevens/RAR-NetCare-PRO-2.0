CREATE TABLE IF NOT EXISTS transfer_usage (
  day INTEGER NOT NULL,
  minute INTEGER NOT NULL,
  client_key TEXT NOT NULL,
  used_bytes INTEGER NOT NULL,
  transfers INTEGER NOT NULL,
  PRIMARY KEY (day, minute, client_key)
) WITHOUT ROWID;
