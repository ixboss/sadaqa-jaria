-- ============================================================================
-- content_schema.sql — Sadaqa Jaria immutable read-only corpus (content.db)
-- Bundled in app resources; opened SQLITE_OPEN_READ_ONLY + PRAGMA query_only=ON
-- ============================================================================

PRAGMA foreign_keys = ON;

-- ----------------------------------------------------------------------------
-- 0. META
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS meta (
  key   TEXT PRIMARY KEY,
  value TEXT NOT NULL
) WITHOUT ROWID;

INSERT OR IGNORE INTO meta (key, value) VALUES
  ('schema_version', '1'),
  ('format',         'sadaqa-content-db-v1'),
  ('created_at',     ''),
  ('sha256',         '');

-- ----------------------------------------------------------------------------
-- 1. QURAN CORPUS
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS surahs (
  number              INTEGER PRIMARY KEY CHECK (number BETWEEN 1 AND 114),
  name_ar             TEXT    NOT NULL,
  name_en             TEXT    NOT NULL,
  name_translit       TEXT    NOT NULL,
  revelation_type     TEXT    NOT NULL CHECK (revelation_type IN ('makkah','madinah')),
  ayah_count          INTEGER NOT NULL CHECK (ayah_count BETWEEN 3 AND 286),
  start_page          INTEGER NOT NULL CHECK (start_page BETWEEN 1 AND 604),
  bismillah_rendered  INTEGER NOT NULL DEFAULT 1 CHECK (bismillah_rendered IN (0,1)),
  order_of_revelation INTEGER
);

CREATE TABLE IF NOT EXISTS mushaf_pages (
  page_number INTEGER PRIMARY KEY CHECK (page_number BETWEEN 1 AND 604),
  line_count  INTEGER NOT NULL DEFAULT 15 CHECK (line_count = 15),
  juz_start   INTEGER CHECK (juz_start BETWEEN 1 AND 30),
  hizb_start  INTEGER CHECK (hizb_start BETWEEN 1 AND 240),
  surah_start INTEGER REFERENCES surahs(number),
  ayah_start  INTEGER,
  plate_note  TEXT
);

CREATE TABLE IF NOT EXISTS ayahs (
  ayah_number     INTEGER PRIMARY KEY CHECK (ayah_number BETWEEN 1 AND 6236),
  surah           INTEGER NOT NULL REFERENCES surahs(number),
  number_in_surah INTEGER NOT NULL CHECK (number_in_surah >= 1),
  page            INTEGER NOT NULL REFERENCES mushaf_pages(page_number),
  juz             INTEGER NOT NULL CHECK (juz BETWEEN 1 AND 30),
  hizb_quarter    INTEGER NOT NULL CHECK (hizb_quarter BETWEEN 1 AND 240),
  text_uthmani    TEXT    NOT NULL,
  text_imlaei     TEXT    NOT NULL,
  sajdah          TEXT    DEFAULT 'none' CHECK (sajdah IN ('none','recommended','obligatory')),
  UNIQUE (surah, number_in_surah)
);
CREATE INDEX IF NOT EXISTS idx_ayahs_surah ON ayahs(surah, number_in_surah);
CREATE INDEX IF NOT EXISTS idx_ayahs_page  ON ayahs(page, ayah_number);
CREATE INDEX IF NOT EXISTS idx_ayahs_juz   ON ayahs(juz, ayah_number);

-- ----------------------------------------------------------------------------
-- 2. MUSHAF GEOMETRY
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS mushaf_lines (
  page_number INTEGER NOT NULL REFERENCES mushaf_pages(page_number),
  line_number INTEGER NOT NULL CHECK (line_number BETWEEN 1 AND 15),
  kind        TEXT    NOT NULL CHECK (kind IN ('text','surah_name','bismillah','blank')),
  ayah_number INTEGER REFERENCES ayahs(ayah_number),
  surah       INTEGER REFERENCES surahs(number),
  text_ar     TEXT,
  glyphs_qpc  TEXT,
  PRIMARY KEY (page_number, line_number)
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS mushaf_words (
  word_id       INTEGER PRIMARY KEY,
  surah         INTEGER NOT NULL REFERENCES surahs(number),
  ayah_number   INTEGER NOT NULL REFERENCES ayahs(ayah_number),
  word_seq      INTEGER NOT NULL CHECK (word_seq >= 1),
  page_number   INTEGER NOT NULL REFERENCES mushaf_pages(page_number),
  line_number   INTEGER NOT NULL CHECK (line_number BETWEEN 1 AND 15),
  line_position INTEGER NOT NULL CHECK (line_position >= 1),
  x             REAL CHECK (x IS NULL OR x BETWEEN 0 AND 1),
  y             REAL CHECK (y IS NULL OR y BETWEEN 0 AND 1),
  width         REAL CHECK (width IS NULL OR (width > 0 AND width <= 1)),
  height        REAL CHECK (height IS NULL OR (height > 0 AND height <= 1)),
  text_uthmani  TEXT NOT NULL,
  glyphs_qpc    TEXT NOT NULL,
  UNIQUE (surah, ayah_number, word_seq)
);
CREATE INDEX IF NOT EXISTS idx_words_ayah ON mushaf_words(surah, ayah_number, word_seq);
CREATE INDEX IF NOT EXISTS idx_words_page ON mushaf_words(page_number, line_number, line_position);

-- ----------------------------------------------------------------------------
-- 3. TAFSIR, TRANSLATIONS & MUTASHABIHAT
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS tafsir_books (
  book_id TEXT    PRIMARY KEY,
  name_ar TEXT    NOT NULL,
  name_en TEXT    NOT NULL,
  author  TEXT    NOT NULL,
  bundled INTEGER NOT NULL DEFAULT 0 CHECK (bundled IN (0,1)),
  version TEXT    NOT NULL DEFAULT '1'
);

CREATE TABLE IF NOT EXISTS tafsirs (
  book_id     TEXT    NOT NULL REFERENCES tafsir_books(book_id) ON DELETE CASCADE,
  ayah_number INTEGER NOT NULL REFERENCES ayahs(ayah_number) ON DELETE CASCADE,
  body        TEXT    NOT NULL,
  PRIMARY KEY (book_id, ayah_number)
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS translation_books (
  book_id  TEXT    PRIMARY KEY,
  name_ar  TEXT    NOT NULL,
  name_en  TEXT    NOT NULL,
  language TEXT    NOT NULL,
  bundled  INTEGER NOT NULL DEFAULT 0 CHECK (bundled IN (0,1)),
  version  TEXT    NOT NULL DEFAULT '1'
);

CREATE TABLE IF NOT EXISTS translations (
  book_id     TEXT    NOT NULL REFERENCES translation_books(book_id) ON DELETE CASCADE,
  ayah_number INTEGER NOT NULL REFERENCES ayahs(ayah_number) ON DELETE CASCADE,
  body        TEXT    NOT NULL,
  PRIMARY KEY (book_id, ayah_number)
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS mutashabihat (
  pair_id      INTEGER PRIMARY KEY,
  ayah_number  INTEGER NOT NULL REFERENCES ayahs(ayah_number) ON DELETE CASCADE,
  similar_ayah INTEGER NOT NULL REFERENCES ayahs(ayah_number) ON DELETE CASCADE,
  note_ar      TEXT,
  similarity   TEXT    NOT NULL DEFAULT 'exact' CHECK (similarity IN ('exact','partial')),
  CHECK (ayah_number <> similar_ayah)
);
CREATE INDEX IF NOT EXISTS idx_mutashabihat_both ON mutashabihat(ayah_number);
CREATE INDEX IF NOT EXISTS idx_mutashabihat_sim  ON mutashabihat(similar_ayah);

-- ----------------------------------------------------------------------------
-- 4. ATHKAR (7 Hisnul Muslim Groups + Categories + Items)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS athkar_groups (
  group_id   TEXT    PRIMARY KEY,
  name_ar    TEXT    NOT NULL,
  name_en    TEXT    NOT NULL,
  icon       TEXT    NOT NULL DEFAULT 'dhikr',
  sort_order INTEGER NOT NULL UNIQUE CHECK (sort_order BETWEEN 1 AND 7)
);

INSERT OR IGNORE INTO athkar_groups (group_id, name_ar, name_en, icon, sort_order) VALUES
  ('daily',      'أذكار اليوم والليلة',  'Day & Night',       'sun',      1),
  ('salah',      'أذكار الصلاة',         'Prayer',            'mosque',   2),
  ('home_food',  'المنزل والطعام',       'Home & Food',       'home',     3),
  ('travel',     'السفر والطريق',        'Travel',            'compass',  4),
  ('hardship',   'الكرب والمرض',         'Distress & Health', 'shield',   5),
  ('social',     'المعاملات والمجالس',   'Social & Etiquette','users',    6),
  ('hajj_jawam', 'الحج وجوامع الدعاء',  'Hajj & Supplications','sparkles',7);

CREATE TABLE IF NOT EXISTS athkar_categories (
  category_id  TEXT    PRIMARY KEY,
  group_id     TEXT    REFERENCES athkar_groups(group_id) ON DELETE SET NULL,
  name_ar      TEXT    NOT NULL,
  name_en      TEXT,
  icon         TEXT    NOT NULL DEFAULT 'dhikr',
  sort_order   INTEGER NOT NULL,
  solar_window TEXT    CHECK (solar_window IN ('fajr','duha','asr','night','after_prayer') OR solar_window IS NULL)
);
CREATE INDEX IF NOT EXISTS idx_athkar_categories_group ON athkar_categories(group_id, sort_order);

CREATE TABLE IF NOT EXISTS athkar_items (
  item_id      TEXT    PRIMARY KEY,
  category_id  TEXT    NOT NULL REFERENCES athkar_categories(category_id) ON DELETE CASCADE,
  sort_order   INTEGER NOT NULL,
  text_ar      TEXT    NOT NULL,
  count_target INTEGER NOT NULL DEFAULT 1 CHECK (count_target BETWEEN 0 AND 1000),
  source_ar    TEXT,
  grade        TEXT    CHECK (grade IN ('sahih','hasan','daif') OR grade IS NULL),
  fadl_ar      TEXT,
  audio_key    TEXT
);
CREATE INDEX IF NOT EXISTS idx_athkar_items_cat ON athkar_items(category_id, sort_order);

-- ----------------------------------------------------------------------------
-- 5. CITIES & AUDIO CATALOG
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cities (
  city_id    INTEGER PRIMARY KEY,
  name_ar    TEXT    NOT NULL,
  name_en    TEXT    NOT NULL,
  country_ar TEXT    NOT NULL,
  country_en TEXT    NOT NULL,
  lat        REAL    NOT NULL CHECK (lat BETWEEN -90 AND 90),
  lng        REAL    NOT NULL CHECK (lng BETWEEN -180 AND 180),
  elevation  REAL    NOT NULL DEFAULT 0,
  timezone   TEXT    NOT NULL,
  population INTEGER,
  is_preseed INTEGER NOT NULL DEFAULT 0 CHECK (is_preseed IN (0,1))
);
CREATE INDEX IF NOT EXISTS idx_cities_name   ON cities(name_ar);
CREATE INDEX IF NOT EXISTS idx_cities_lookup ON cities(country_en, name_en);

CREATE TABLE IF NOT EXISTS reciters (
  reciter_id              TEXT    PRIMARY KEY,
  name_ar                 TEXT    NOT NULL,
  name_en                 TEXT    NOT NULL,
  style                   TEXT    NOT NULL CHECK (style IN ('murattal','mujawwad')),
  word_segments_available INTEGER NOT NULL DEFAULT 0 CHECK (word_segments_available IN (0,1)),
  manifest_version        TEXT    NOT NULL DEFAULT '1'
);

CREATE TABLE IF NOT EXISTS audio_ayah_offsets (
  reciter_id  TEXT    NOT NULL REFERENCES reciters(reciter_id) ON DELETE CASCADE,
  surah       INTEGER NOT NULL REFERENCES surahs(number) ON DELETE CASCADE,
  ayah_number INTEGER NOT NULL REFERENCES ayahs(ayah_number) ON DELETE CASCADE,
  start_ms    INTEGER NOT NULL CHECK (start_ms >= 0),
  end_ms      INTEGER NOT NULL CHECK (end_ms > start_ms),
  PRIMARY KEY (reciter_id, ayah_number)
) WITHOUT ROWID;

CREATE TABLE IF NOT EXISTS audio_word_segments (
  reciter_id  TEXT    NOT NULL REFERENCES reciters(reciter_id) ON DELETE CASCADE,
  surah       INTEGER NOT NULL REFERENCES surahs(number) ON DELETE CASCADE,
  ayah_number INTEGER NOT NULL REFERENCES ayahs(ayah_number) ON DELETE CASCADE,
  word_seq    INTEGER NOT NULL CHECK (word_seq >= 1),
  start_ms    INTEGER NOT NULL CHECK (start_ms >= 0),
  end_ms      INTEGER NOT NULL CHECK (end_ms > start_ms),
  PRIMARY KEY (reciter_id, ayah_number, word_seq),
  FOREIGN KEY (surah, ayah_number, word_seq) REFERENCES mushaf_words(surah, ayah_number, word_seq)
) WITHOUT ROWID;

-- ----------------------------------------------------------------------------
-- 6. FTS5 SEARCH INDEXES (pre-normalized 5-step Arabic pipeline)
-- ----------------------------------------------------------------------------
CREATE VIRTUAL TABLE IF NOT EXISTS fts_ayahs USING fts5(
  text_norm,
  tokenize='unicode61 remove_diacritics 2'
);

CREATE VIRTUAL TABLE IF NOT EXISTS fts_athkar USING fts5(
  text_norm,
  tokenize='unicode61 remove_diacritics 2'
);

CREATE VIRTUAL TABLE IF NOT EXISTS fts_cities USING fts5(
  name_norm, country_norm,
  tokenize='unicode61 remove_diacritics 2'
);

-- ----------------------------------------------------------------------------
-- 7. VIEWS
-- ----------------------------------------------------------------------------
CREATE VIEW IF NOT EXISTS v_page_words AS
SELECT w.page_number,
       w.line_number,
       w.line_position,
       w.word_id,
       w.x, w.y, w.width, w.height,
       w.text_uthmani AS word_text,
       w.glyphs_qpc,
       w.surah,
       w.ayah_number,
       w.word_seq,
       a.number_in_surah,
       a.text_uthmani AS ayah_text
FROM   mushaf_words w
JOIN   ayahs a ON a.ayah_number = w.ayah_number
ORDER  BY w.page_number, w.line_number, w.line_position;

CREATE VIEW IF NOT EXISTS v_ayah_full AS
SELECT a.ayah_number, a.surah, a.number_in_surah, a.page, a.juz, a.hizb_quarter,
       a.text_uthmani, a.text_imlaei, a.sajdah,
       s.name_ar AS surah_name_ar, s.name_en AS surah_name_en,
       s.bismillah_rendered
FROM   ayahs a
JOIN   surahs s ON s.number = a.surah;
