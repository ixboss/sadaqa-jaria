-- ============================================================================
-- user_schema.sql — Sadaqa Jaria private read-write user database (user.db)
-- Sole owner: crates/core (WAL mode). ZERO cross-DB REFERENCES to content.db;
-- referential bounds enforced via CHECK constraints + Rust StoragePort.
-- ============================================================================

PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS schema_version (
  version     INTEGER PRIMARY KEY CHECK (version >= 1),
  applied_at  INTEGER NOT NULL DEFAULT 0,
  description TEXT    NOT NULL DEFAULT ''
);

INSERT OR IGNORE INTO schema_version (version, applied_at, description) VALUES
  (1, 0, 'sadaqa-user-db-v1');

CREATE TABLE IF NOT EXISTS user_meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
) WITHOUT ROWID;

INSERT OR IGNORE INTO user_meta (key, value) VALUES
  ('schema_version', '1'),
  ('format',         'sadaqa-user-db-v1');

-- 1. Reading position (instant resume anchor)
CREATE TABLE IF NOT EXISTS user_progress (
  uuid        TEXT    PRIMARY KEY,
  page        INTEGER NOT NULL CHECK (page BETWEEN 1 AND 604),
  line_number INTEGER NOT NULL DEFAULT 1 CHECK (line_number BETWEEN 1 AND 15),
  surah       INTEGER CHECK (surah IS NULL OR surah BETWEEN 1 AND 114),
  ayah_number INTEGER CHECK (ayah_number IS NULL OR ayah_number BETWEEN 1 AND 6236),
  updated_at  INTEGER NOT NULL
);

-- 2. Bookmarks
CREATE TABLE IF NOT EXISTS bookmarks (
  uuid        TEXT    PRIMARY KEY,
  page        INTEGER NOT NULL CHECK (page BETWEEN 1 AND 604),
  line_number INTEGER CHECK (line_number IS NULL OR line_number BETWEEN 1 AND 15),
  ayah_number INTEGER CHECK (ayah_number IS NULL OR ayah_number BETWEEN 1 AND 6236),
  label_ar    TEXT,
  created_at  INTEGER NOT NULL,
  updated_at  INTEGER NOT NULL,
  deleted     INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1))
);
CREATE INDEX IF NOT EXISTS idx_bookmarks_page ON bookmarks(page);

-- 3. Highlights
CREATE TABLE IF NOT EXISTS highlights (
  uuid        TEXT    PRIMARY KEY,
  ayah_number INTEGER NOT NULL CHECK (ayah_number BETWEEN 1 AND 6236),
  word_start  INTEGER NOT NULL CHECK (word_start >= 1),
  word_end    INTEGER NOT NULL CHECK (word_end >= word_start),
  color_key   TEXT    NOT NULL DEFAULT 'gold' CHECK (color_key IN ('gold','emerald','rose','sky','none')),
  updated_at  INTEGER NOT NULL,
  deleted     INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1))
);

-- 4. Personal reflections / notes
CREATE TABLE IF NOT EXISTS notes (
  uuid        TEXT    PRIMARY KEY,
  ayah_number INTEGER CHECK (ayah_number IS NULL OR ayah_number BETWEEN 1 AND 6236),
  body        TEXT    NOT NULL,
  created_at  INTEGER NOT NULL,
  updated_at  INTEGER NOT NULL,
  deleted     INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1))
);
CREATE INDEX IF NOT EXISTS idx_notes_ayah ON notes(ayah_number);

-- 5. Khatmah plans & page completion log
CREATE TABLE IF NOT EXISTS khatmah_plans (
  uuid        TEXT    PRIMARY KEY,
  name_ar     TEXT    NOT NULL DEFAULT 'ختمتي',
  mode        TEXT    NOT NULL CHECK (mode IN ('deadline','rate')),
  start_date  TEXT    NOT NULL,
  end_date    TEXT,
  daily_pages INTEGER CHECK (daily_pages IS NULL OR daily_pages BETWEEN 1 AND 604),
  active      INTEGER NOT NULL DEFAULT 1 CHECK (active IN (0,1)),
  created_at  INTEGER NOT NULL,
  updated_at  INTEGER NOT NULL,
  deleted     INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1)),
  CHECK ( (mode = 'deadline' AND end_date IS NOT NULL)
       OR (mode = 'rate'     AND daily_pages IS NOT NULL) )
);

CREATE TABLE IF NOT EXISTS khatmah_page_log (
  plan_uuid    TEXT    NOT NULL REFERENCES khatmah_plans(uuid) ON DELETE CASCADE,
  page         INTEGER NOT NULL CHECK (page BETWEEN 1 AND 604),
  completed_at INTEGER NOT NULL,
  PRIMARY KEY (plan_uuid, page)
) WITHOUT ROWID;

CREATE VIEW IF NOT EXISTS v_khatmah_progress AS
SELECT p.uuid,
       COUNT(l.page)       AS completed_pages,
       604 - COUNT(l.page) AS remaining_pages,
       MAX(l.completed_at) AS last_completed_at
FROM   khatmah_plans p
LEFT JOIN khatmah_page_log l ON l.plan_uuid = p.uuid
WHERE  p.deleted = 0 AND p.active = 1
GROUP  BY p.uuid;

-- 6. Athkar daily session state (item_id validated against content.db by Rust StoragePort)
CREATE TABLE IF NOT EXISTS adhkar_state (
  item_id      TEXT    NOT NULL CHECK (length(item_id) > 0),
  day_key      TEXT    NOT NULL,
  count        INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
  completed_at INTEGER,
  updated_at   INTEGER NOT NULL,
  PRIMARY KEY (item_id, day_key)
) WITHOUT ROWID;

-- 7. Electronic Tasbih
CREATE TABLE IF NOT EXISTS tasbih_counters (
  uuid           TEXT    PRIMARY KEY,
  label_ar       TEXT    NOT NULL,
  dhikr_text     TEXT    NOT NULL,
  target         INTEGER CHECK (target IS NULL OR target BETWEEN 1 AND 100000),
  count          INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
  total_lifetime INTEGER NOT NULL DEFAULT 0 CHECK (total_lifetime >= 0),
  sort_order     INTEGER NOT NULL DEFAULT 0,
  updated_at     INTEGER NOT NULL,
  deleted        INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1))
);

CREATE TABLE IF NOT EXISTS tasbih_sessions (
  uuid         TEXT    PRIMARY KEY,
  counter_uuid TEXT    NOT NULL REFERENCES tasbih_counters(uuid) ON DELETE CASCADE,
  count_delta  INTEGER NOT NULL CHECK (count_delta > 0),
  occurred_at  INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_tasbih_sessions_counter ON tasbih_sessions(counter_uuid, occurred_at);

-- 8. Streaks
CREATE TABLE IF NOT EXISTS streak_days (
  kind    TEXT    NOT NULL CHECK (kind IN ('adhkar_morning','adhkar_evening','tasbih','khatmah')),
  day_key TEXT    NOT NULL,
  done_at INTEGER NOT NULL,
  PRIMARY KEY (kind, day_key)
) WITHOUT ROWID;

-- 9. User settings (JSON values)
CREATE TABLE IF NOT EXISTS user_settings (
  key        TEXT    PRIMARY KEY,
  value      TEXT    NOT NULL,
  updated_at INTEGER NOT NULL
) WITHOUT ROWID;

-- 10. Prayer overrides (city_id validated by Rust StoragePort)
CREATE TABLE IF NOT EXISTS prayer_overrides (
  city_id      INTEGER PRIMARY KEY CHECK (city_id >= 1),
  offsets_json TEXT    NOT NULL DEFAULT '{}',
  hijri_adjust INTEGER NOT NULL DEFAULT 0 CHECK (hijri_adjust BETWEEN -3 AND 3)
);

-- 11. Audio packs install state (reciter_id validated by Rust StoragePort)
CREATE TABLE IF NOT EXISTS audio_packs_state (
  reciter_id  TEXT    NOT NULL CHECK (length(reciter_id) > 0),
  scope       TEXT    NOT NULL DEFAULT 'full_quran' CHECK (scope IN ('full_quran','surah_subset')),
  status      TEXT    NOT NULL DEFAULT 'idle' CHECK (status IN ('idle','downloading','ready','partial')),
  bytes       INTEGER NOT NULL DEFAULT 0 CHECK (bytes >= 0),
  surahs_json TEXT    NOT NULL DEFAULT '[]',
  updated_at  INTEGER NOT NULL,
  PRIMARY KEY (reciter_id, scope)
) WITHOUT ROWID;

-- 12. Backup / restore audit log
CREATE TABLE IF NOT EXISTS backup_log (
  id             INTEGER PRIMARY KEY,
  direction      TEXT    NOT NULL CHECK (direction IN ('export','import')),
  mode           TEXT    CHECK (mode IN ('merge','replace') OR mode IS NULL),
  format_version INTEGER,
  counts_json    TEXT    NOT NULL DEFAULT '{}',
  created_at     INTEGER NOT NULL
);

-- ============================================================================
-- V2.0 RESERVED HOOKS (present in V1.0 schema; zero migration needed for V2.0)
-- ============================================================================

-- 13. Salah event-log (4 states: prayed, late, missed, exempt)
CREATE TABLE IF NOT EXISTS salah_log (
  uuid        TEXT    PRIMARY KEY,
  day_key     TEXT    NOT NULL,
  prayer_name TEXT    NOT NULL CHECK (prayer_name IN ('fajr','dhuhr','asr','maghrib','isha')),
  status      TEXT    NOT NULL CHECK (status IN ('prayed','late','missed','exempt')),
  logged_at   INTEGER NOT NULL,
  updated_at  INTEGER NOT NULL,
  deleted     INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1))
);
CREATE INDEX IF NOT EXISTS idx_salah_log_day ON salah_log(day_key, prayer_name);

-- 14. Exemption ranges (empty in V1.0; reserved for V2.0)
CREATE TABLE IF NOT EXISTS exemption_ranges (
  uuid       TEXT    PRIMARY KEY,
  start_date TEXT    NOT NULL,
  end_date   TEXT,
  reason     TEXT,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL,
  deleted    INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1))
);
CREATE INDEX IF NOT EXISTS idx_exemption_ranges_dates ON exemption_ranges(start_date, end_date);

-- ============================================================================
-- WAVE 1 UNIFIED CROSS-PLATFORM TABLES (iOS V1.0 + Android Compose + Desktop)
-- Idempotent additive tables; Rust crates/core is sole writer.
-- ============================================================================

-- 15. Ayah-level highlights (surah:ayah keyed)
CREATE TABLE IF NOT EXISTS ayah_highlights (
  id            TEXT    PRIMARY KEY,
  surah_number  INTEGER NOT NULL CHECK (surah_number BETWEEN 1 AND 114),
  ayah_number   INTEGER NOT NULL CHECK (ayah_number >= 1),
  page_number   INTEGER NOT NULL CHECK (page_number BETWEEN 1 AND 604),
  color_key     TEXT    NOT NULL DEFAULT 'gold' CHECK (color_key IN ('gold','emerald','rose','sky','amber','none')),
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL,
  UNIQUE(surah_number, ayah_number)
);
CREATE INDEX IF NOT EXISTS idx_ayah_highlights_page ON ayah_highlights(page_number);

-- 16. Personal Ayah Tadabbur notes (unique per surah:ayah)
CREATE TABLE IF NOT EXISTS ayah_notes (
  id            TEXT    PRIMARY KEY,
  surah_number  INTEGER NOT NULL CHECK (surah_number BETWEEN 1 AND 114),
  ayah_number   INTEGER NOT NULL CHECK (ayah_number >= 1),
  page_number   INTEGER NOT NULL CHECK (page_number BETWEEN 1 AND 604),
  text          TEXT    NOT NULL CHECK (length(trim(text)) > 0),
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL,
  UNIQUE(surah_number, ayah_number)
);
CREATE INDEX IF NOT EXISTS idx_ayah_notes_page ON ayah_notes(page_number);

-- 17. Reading progress (current page, daily wird, khatmah state)
CREATE TABLE IF NOT EXISTS reading_progress (
  id                      TEXT    PRIMARY KEY DEFAULT 'default',
  current_page            INTEGER NOT NULL DEFAULT 1 CHECK (current_page BETWEEN 1 AND 604),
  daily_wird_pages        INTEGER NOT NULL DEFAULT 20 CHECK (daily_wird_pages BETWEEN 1 AND 604),
  khatmah_target_days     INTEGER NOT NULL DEFAULT 30 CHECK (khatmah_target_days BETWEEN 1 AND 365),
  khatmah_completed_pages INTEGER NOT NULL DEFAULT 0 CHECK (khatmah_completed_pages BETWEEN 0 AND 604),
  updated_at_ms           INTEGER NOT NULL DEFAULT 0
);

-- 18. Tasbih state (unified cross-platform counter state)
CREATE TABLE IF NOT EXISTS tasbih_state (
  id             TEXT    PRIMARY KEY,
  label_ar       TEXT    NOT NULL,
  dhikr_text     TEXT    NOT NULL DEFAULT '',
  target         INTEGER NOT NULL DEFAULT 33 CHECK (target BETWEEN 1 AND 100000),
  count          INTEGER NOT NULL DEFAULT 0 CHECK (count >= 0),
  total_lifetime INTEGER NOT NULL DEFAULT 0 CHECK (total_lifetime >= 0),
  sort_order     INTEGER NOT NULL DEFAULT 0,
  updated_at_ms  INTEGER NOT NULL DEFAULT 0
);

-- 19. Personal Duas (offline user-authored supplications)
CREATE TABLE IF NOT EXISTS personal_duas (
  id            TEXT    PRIMARY KEY,
  title         TEXT    NOT NULL DEFAULT '',
  body          TEXT    NOT NULL CHECK (length(trim(body)) > 0),
  category      TEXT    NOT NULL DEFAULT 'general',
  pinned        INTEGER NOT NULL DEFAULT 0 CHECK (pinned IN (0,1)),
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_personal_duas_updated ON personal_duas(updated_at_ms DESC);

-- 20. User preferences (JSON key/value: alerts, digits 123/Arabic-Indic, audio speed/repeat, theme)
CREATE TABLE IF NOT EXISTS user_preferences (
  key           TEXT    PRIMARY KEY,
  value_json    TEXT    NOT NULL,
  updated_at_ms INTEGER NOT NULL DEFAULT 0
) WITHOUT ROWID;
