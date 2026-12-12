//! Split SQLite storage (`content.db` RO + `user.db` RW WAL) implementation.

use crate::search::fts_query;
use crate::{CoreError, CoreResult};
use rusqlite::{Connection, OpenFlags, OptionalExtension, params};
use std::fs;
use std::path::Path;

pub use crate::storage_models::{
    AthkarGroupRecord, AthkarItemRecord, AthkarSearchHit, AyahHighlightRecord, AyahNoteRecord,
    AyahRecord, AyahSearchHit, AyahTafsirRecord, BookmarkRecord, CitySearchHit, ExemptionRange,
    MushafAyahRecord, MushafLineRecord, MushafPageRecord, SalahLogEntry, SalahName, SalahStatus,
    SearchHitRecord, StoragePort, SurahRecord, UserProgress, WidgetPrayerItem, WidgetSnapshot,
    read_widget_snapshot_json, write_widget_snapshot_json,
};

pub const CONTENT_SCHEMA_SQL: &str = include_str!("../sql/content_schema.sql");
pub const USER_SCHEMA_SQL: &str = include_str!("../sql/user_schema.sql");

/// Concrete SQLite implementation enforcing RO `content.db` and RW WAL `user.db`.
pub struct SqliteStorage {
    content: Connection,
    user: Connection,
}

impl SqliteStorage {
    /// Open `content.db` strictly read-only (`SQLITE_OPEN_READ_ONLY` + `PRAGMA query_only = ON`)
    /// and `user.db` read-write in WAL mode, applying `USER_SCHEMA_SQL` idempotently.
    pub fn open(content_db_path: &Path, user_db_path: &Path) -> CoreResult<Self> {
        let content = Connection::open_with_flags(
            content_db_path,
            OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_NO_MUTEX,
        )?;
        content.execute_batch("PRAGMA query_only = ON; PRAGMA foreign_keys = ON;")?;

        if let Some(parent) = user_db_path.parent()
            && !parent.as_os_str().is_empty()
        {
            fs::create_dir_all(parent)?;
        }
        let user = Connection::open_with_flags(
            user_db_path,
            OpenFlags::SQLITE_OPEN_READ_WRITE
                | OpenFlags::SQLITE_OPEN_CREATE
                | OpenFlags::SQLITE_OPEN_NO_MUTEX,
        )?;
        user.execute_batch(
            "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA foreign_keys = ON;",
        )?;
        user.execute_batch(USER_SCHEMA_SQL)?;

        Ok(Self { content, user })
    }

    pub fn content_conn(&self) -> &Connection {
        &self.content
    }

    pub fn user_conn(&self) -> &Connection {
        &self.user
    }

    pub fn user_conn_mut(&mut self) -> &mut Connection {
        &mut self.user
    }

    fn validate_page(page: u32) -> CoreResult<()> {
        if !(1..=604).contains(&page) {
            return Err(CoreError::InvalidInput(format!(
                "page out of range 1..=604: {page}"
            )));
        }
        Ok(())
    }

    fn validate_ayah_opt(ayah_number: Option<u32>) -> CoreResult<()> {
        if let Some(a) = ayah_number
            && !(1..=6236).contains(&a)
        {
            return Err(CoreError::InvalidInput(format!(
                "ayah_number out of range 1..=6236: {a}"
            )));
        }
        Ok(())
    }
}

impl StoragePort for SqliteStorage {
    fn get_surah(&self, number: u32) -> CoreResult<Option<SurahRecord>> {
        self.content
            .query_row(
                "SELECT number, name_ar, name_en, name_translit, revelation_type, ayah_count, start_page
                 FROM surahs WHERE number = ?1",
                params![number],
                |row| {
                    Ok(SurahRecord {
                        number: row.get(0)?,
                        name_ar: row.get(1)?,
                        name_en: row.get(2)?,
                        name_translit: row.get(3)?,
                        revelation_type: row.get(4)?,
                        ayah_count: row.get(5)?,
                        start_page: row.get(6)?,
                    })
                },
            )
            .optional()
            .map_err(CoreError::from)
    }

    fn get_ayah(&self, ayah_number: u32) -> CoreResult<Option<AyahRecord>> {
        self.content
            .query_row(
                "SELECT ayah_number, surah, number_in_surah, page, juz, text_uthmani, text_imlaei
                 FROM ayahs WHERE ayah_number = ?1",
                params![ayah_number],
                |row| {
                    Ok(AyahRecord {
                        ayah_number: row.get(0)?,
                        surah: row.get(1)?,
                        number_in_surah: row.get(2)?,
                        page: row.get(3)?,
                        juz: row.get(4)?,
                        text_uthmani: row.get(5)?,
                        text_imlaei: row.get(6)?,
                    })
                },
            )
            .optional()
            .map_err(CoreError::from)
    }

    fn get_mushaf_page(&self, page: u32) -> CoreResult<MushafPageRecord> {
        Self::validate_page(page)?;

        let page_meta: Option<(Option<u32>, Option<u32>)> = self
            .content
            .query_row(
                "SELECT juz_start, hizb_start FROM mushaf_pages WHERE page_number = ?1",
                params![page],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .optional()?;

        let mut line_stmt = self.content.prepare(
            "SELECT l.line_number,
                    l.kind,
                    l.surah,
                    COALESCE(
                        l.ayah_number,
                        (SELECT w.ayah_number
                         FROM mushaf_words w
                         WHERE w.page_number = l.page_number
                           AND w.line_number = l.line_number
                           AND w.ayah_number IS NOT NULL
                         ORDER BY w.line_position ASC
                         LIMIT 1)
                    ) AS ayah_number,
                    COALESCE(
                        NULLIF(l.glyphs_qpc, ''),
                        (SELECT GROUP_CONCAT(glyphs_qpc, ' ')
                         FROM (SELECT w.glyphs_qpc
                               FROM mushaf_words w
                               WHERE w.page_number = l.page_number
                                 AND w.line_number = l.line_number
                               ORDER BY w.line_position ASC)),
                        ''
                    ) AS code_v1,
                    COALESCE(
                        NULLIF(l.text_ar, ''),
                        (SELECT GROUP_CONCAT(text_uthmani, ' ')
                         FROM (SELECT w.text_uthmani
                               FROM mushaf_words w
                               WHERE w.page_number = l.page_number
                                 AND w.line_number = l.line_number
                               ORDER BY w.line_position ASC)),
                        ''
                    ) AS text_qpc_hafs,
                    s.name_ar
             FROM mushaf_lines l
             LEFT JOIN surahs s ON s.number = l.surah
             WHERE l.page_number = ?1
             ORDER BY l.line_number ASC",
        )?;
        let mut lines = Vec::new();
        let mut surah_headers = Vec::new();
        let line_rows = line_stmt.query_map(params![page], |row| {
            Ok((
                MushafLineRecord {
                    line_number: row.get(0)?,
                    kind: row.get(1)?,
                    surah: row.get(2)?,
                    ayah_number: row.get(3)?,
                    code_v1: row.get(4)?,
                    text_qpc_hafs: row.get(5)?,
                },
                row.get::<_, Option<String>>(6)?,
            ))
        })?;
        for row in line_rows {
            let (line, surah_name_ar) = row?;
            if line.kind == "surah_name" {
                let header = surah_name_ar
                    .filter(|s| !s.is_empty())
                    .unwrap_or_else(|| line.text_qpc_hafs.clone());
                if !header.is_empty() {
                    surah_headers.push(header);
                }
            }
            lines.push(line);
        }

        let mut ayah_stmt = self.content.prepare(
            "SELECT a.ayah_number, a.surah, a.number_in_surah,
                    s.name_ar, s.name_en, a.page, a.juz,
                    a.text_uthmani, a.text_imlaei
             FROM ayahs a
             JOIN surahs s ON s.number = a.surah
             WHERE a.page = ?1
             ORDER BY a.ayah_number ASC",
        )?;
        let ayahs: Vec<MushafAyahRecord> = ayah_stmt
            .query_map(params![page], |row| {
                Ok(MushafAyahRecord {
                    ayah_number: row.get(0)?,
                    surah: row.get(1)?,
                    number_in_surah: row.get(2)?,
                    surah_name_ar: row.get(3)?,
                    surah_name_en: row.get(4)?,
                    page: row.get(5)?,
                    juz: row.get(6)?,
                    text_qpc_hafs: row.get(7)?,
                    text_norm: row.get(8)?,
                })
            })?
            .collect::<Result<Vec<_>, _>>()?;

        if page_meta.is_none() && lines.is_empty() && ayahs.is_empty() {
            return Err(CoreError::NotFound(format!("mushaf page {page} not found")));
        }

        let (juz_start, hizb_start) = page_meta.unwrap_or((None, None));
        let juz = juz_start
            .or_else(|| ayahs.first().map(|a| a.juz))
            .unwrap_or(1);
        let hizb = hizb_start
            .or_else(|| {
                self.content
                    .query_row(
                        "SELECT MIN(hizb_quarter) FROM ayahs WHERE page = ?1",
                        params![page],
                        |r| r.get::<_, Option<u32>>(0),
                    )
                    .ok()
                    .flatten()
            })
            .unwrap_or(1);

        Ok(MushafPageRecord {
            page_number: page,
            juz,
            hizb,
            surah_headers,
            lines,
            ayahs,
        })
    }

    fn get_ayah_tafsir(&self, surah: u32, ayah: u32) -> CoreResult<AyahTafsirRecord> {
        if !(1..=114).contains(&surah) || ayah == 0 {
            return Err(CoreError::InvalidInput(format!(
                "invalid surah:ayah {surah}:{ayah}"
            )));
        }
        self.content
            .query_row(
                "SELECT a.ayah_number,
                        a.surah,
                        a.number_in_surah,
                        COALESCE(tf.body, ''),
                        COALESCE(tr.body, '')
                 FROM ayahs a
                 LEFT JOIN tafsirs tf ON tf.ayah_number = a.ayah_number AND tf.book_id = 'muyassar'
                 LEFT JOIN translations tr ON tr.ayah_number = a.ayah_number AND tr.book_id = 'en_sahih'
                 WHERE a.surah = ?1 AND a.number_in_surah = ?2",
                params![surah, ayah],
                |row| {
                    Ok(AyahTafsirRecord {
                        ayah_number: row.get(0)?,
                        surah: row.get(1)?,
                        number_in_surah: row.get(2)?,
                        tafsir_muyassar_ar: row.get(3)?,
                        translation_en: row.get(4)?,
                    })
                },
            )
            .optional()?
            .ok_or_else(|| CoreError::NotFound(format!("ayah {surah}:{ayah} not found")))
    }

    fn list_athkar_groups(&self) -> CoreResult<Vec<AthkarGroupRecord>> {
        let mut stmt = self.content.prepare(
            "SELECT g.group_id,
                    g.name_ar,
                    g.name_en,
                    g.icon,
                    g.sort_order,
                    COUNT(DISTINCT c.category_id) AS category_count,
                    COUNT(i.item_id) AS item_count
             FROM athkar_groups g
             LEFT JOIN athkar_categories c ON c.group_id = g.group_id
             LEFT JOIN athkar_items i ON i.category_id = c.category_id
             GROUP BY g.group_id, g.name_ar, g.name_en, g.icon, g.sort_order
             ORDER BY g.sort_order ASC",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(AthkarGroupRecord {
                group_id: row.get(0)?,
                name_ar: row.get(1)?,
                name_en: row.get(2)?,
                icon: row.get(3)?,
                sort_order: row.get(4)?,
                category_count: row.get(5)?,
                item_count: row.get(6)?,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn list_athkar_by_category(&self, category_key: &str) -> CoreResult<Vec<AthkarItemRecord>> {
        let key = category_key.trim().to_lowercase();
        if key.is_empty() {
            return Err(CoreError::InvalidInput("category_key must not be empty".into()));
        }
        let base_select = "SELECT i.item_id, i.category_id, c.name_ar, COALESCE(c.group_id, ''),
                                  i.sort_order, i.text_ar, i.count_target, i.source_ar, i.fadl_ar
                           FROM athkar_items i
                           JOIN athkar_categories c ON c.category_id = i.category_id";
        let order_by = " ORDER BY c.sort_order ASC, i.sort_order ASC";

        let (where_clause, bind_param): (&str, Option<&str>) = match key.as_str() {
            "morning" => (
                " WHERE c.solar_window = 'fajr' OR c.name_ar LIKE '%الصباح%' OR c.category_id = 'morning'",
                None,
            ),
            "evening" => (
                " WHERE c.solar_window = 'asr' OR c.name_ar LIKE '%المساء%' OR c.category_id = 'evening'",
                None,
            ),
            "sleep" => (
                " WHERE c.category_id IN ('sleep', 'cat-29') OR (c.solar_window = 'night' AND c.category_id NOT IN ('cat-1', 'cat-31') AND c.name_ar NOT LIKE '%الاستيقاظ%' AND c.name_ar NOT LIKE '%الِاسْتِيقَاظ%' AND c.name_ar NOT LIKE '%الفزع%' AND c.name_ar NOT LIKE '%الفَزَع%')",
                None,
            ),
            "after_prayer" => (
                " WHERE c.solar_window = 'after_prayer' OR c.name_ar LIKE '%بعد السلام%' OR c.category_id = 'after_prayer'",
                None,
            ),
            "ruqyah" => (
                " WHERE c.name_ar LIKE '%الرقية%' OR c.name_ar LIKE '%رقية%' OR c.group_id = 'distress_ruqyah' OR c.category_id = 'ruqyah'",
                None,
            ),
            _ => (" WHERE c.group_id = ?1 OR c.category_id = ?1", Some(key.as_str())),
        };

        let sql = format!("{base_select}{where_clause}{order_by}");
        let mut stmt = self.content.prepare(&sql)?;
        let map_row = |row: &rusqlite::Row<'_>| {
            Ok(AthkarItemRecord {
                item_id: row.get(0)?,
                category_id: row.get(1)?,
                category_name_ar: row.get(2)?,
                group_id: row.get(3)?,
                sort_order: row.get(4)?,
                text_ar: row.get(5)?,
                count_target: row.get(6)?,
                source_ar: row.get(7)?,
                fadl_ar: row.get(8)?,
            })
        };
        let rows = if let Some(param) = bind_param {
            stmt.query_map(params![param], map_row)?
                .collect::<Result<Vec<_>, _>>()?
        } else {
            stmt.query_map([], map_row)?
                .collect::<Result<Vec<_>, _>>()?
        };
        Ok(rows)
    }

    fn search_content_fts(&self, query: &str, limit: usize) -> CoreResult<Vec<SearchHitRecord>> {
        if limit == 0 {
            return Ok(Vec::new());
        }
        let Some(match_expr) = fts_query(query) else {
            return Ok(Vec::new());
        };

        let mut ayah_stmt = self.content.prepare(
            "SELECT a.ayah_number, a.surah, a.number_in_surah, a.page, s.name_ar, a.text_uthmani
             FROM fts_ayahs f
             JOIN ayahs a ON a.ayah_number = f.rowid
             JOIN surahs s ON s.number = a.surah
             WHERE fts_ayahs MATCH ?1
             ORDER BY bm25(fts_ayahs)
             LIMIT ?2",
        )?;
        let ayah_hits: Vec<SearchHitRecord> = ayah_stmt
            .query_map(params![match_expr, limit as i64], |row| {
                let ayah_num: u32 = row.get(0)?;
                let surah: u32 = row.get(1)?;
                let num_in_surah: u32 = row.get(2)?;
                let page: u32 = row.get(3)?;
                let surah_name_ar: String = row.get(4)?;
                let snippet: String = row.get(5)?;
                Ok(SearchHitRecord {
                    kind: "ayah".to_string(),
                    id: ayah_num.to_string(),
                    title: format!("{surah_name_ar} ({surah}:{num_in_surah})"),
                    snippet,
                    page: Some(page),
                    surah: Some(surah),
                    ayah: Some(num_in_surah),
                    category_id: None,
                })
            })?
            .collect::<Result<Vec<_>, _>>()?;

        let mut athkar_stmt = self.content.prepare(
            "SELECT i.item_id, i.category_id, COALESCE(c.name_ar, i.category_id), i.text_ar
             FROM fts_athkar f
             JOIN athkar_items i ON i.rowid = f.rowid
             LEFT JOIN athkar_categories c ON c.category_id = i.category_id
             WHERE fts_athkar MATCH ?1
             ORDER BY bm25(fts_athkar)
             LIMIT ?2",
        )?;
        let athkar_hits: Vec<SearchHitRecord> = athkar_stmt
            .query_map(params![match_expr, limit as i64], |row| {
                let item_id: String = row.get(0)?;
                let category_id: String = row.get(1)?;
                let title: String = row.get(2)?;
                let snippet: String = row.get(3)?;
                Ok(SearchHitRecord {
                    kind: "athkar".to_string(),
                    id: item_id,
                    title,
                    snippet,
                    page: None,
                    surah: None,
                    ayah: None,
                    category_id: Some(category_id),
                })
            })?
            .collect::<Result<Vec<_>, _>>()?;

        // Interleave Quran and Athkar hits so both corpora surface within `limit`.
        let mut combined = Vec::with_capacity(limit.min(ayah_hits.len() + athkar_hits.len()));
        let mut a_iter = ayah_hits.into_iter();
        let mut t_iter = athkar_hits.into_iter();
        while combined.len() < limit {
            let next_a = a_iter.next();
            let next_t = t_iter.next();
            if next_a.is_none() && next_t.is_none() {
                break;
            }
            if let Some(a) = next_a {
                combined.push(a);
                if combined.len() >= limit {
                    break;
                }
            }
            if let Some(t) = next_t {
                combined.push(t);
            }
        }
        Ok(combined)
    }

    fn search_ayahs(&self, query: &str, limit: usize) -> CoreResult<Vec<AyahSearchHit>> {
        let Some(match_expr) = fts_query(query) else {
            return Ok(Vec::new());
        };
        let mut stmt = self.content.prepare(
            "SELECT a.ayah_number, a.surah, a.number_in_surah, a.page, a.text_uthmani
             FROM fts_ayahs f
             JOIN ayahs a ON a.ayah_number = f.rowid
             WHERE fts_ayahs MATCH ?1
             ORDER BY bm25(fts_ayahs)
             LIMIT ?2",
        )?;
        let rows = stmt.query_map(params![match_expr, limit as i64], |row| {
            Ok(AyahSearchHit {
                ayah_number: row.get(0)?,
                surah: row.get(1)?,
                number_in_surah: row.get(2)?,
                page: row.get(3)?,
                text_uthmani: row.get(4)?,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn search_athkar(&self, query: &str, limit: usize) -> CoreResult<Vec<AthkarSearchHit>> {
        let Some(match_expr) = fts_query(query) else {
            return Ok(Vec::new());
        };
        let mut stmt = self.content.prepare(
            "SELECT i.item_id, i.category_id, i.text_ar, i.count_target
             FROM fts_athkar f
             JOIN athkar_items i ON i.rowid = f.rowid
             WHERE fts_athkar MATCH ?1
             ORDER BY bm25(fts_athkar)
             LIMIT ?2",
        )?;
        let rows = stmt.query_map(params![match_expr, limit as i64], |row| {
            Ok(AthkarSearchHit {
                item_id: row.get(0)?,
                category_id: row.get(1)?,
                text_ar: row.get(2)?,
                count_target: row.get(3)?,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn search_cities(&self, query: &str, limit: usize) -> CoreResult<Vec<CitySearchHit>> {
        let Some(match_expr) = fts_query(query) else {
            return Ok(Vec::new());
        };
        let mut stmt = self.content.prepare(
            "SELECT c.city_id, c.name_ar, c.name_en, c.country_en, c.lat, c.lng, c.timezone
             FROM fts_cities f
             JOIN cities c ON c.city_id = f.rowid
             WHERE fts_cities MATCH ?1
             ORDER BY bm25(fts_cities)
             LIMIT ?2",
        )?;
        let rows = stmt.query_map(params![match_expr, limit as i64], |row| {
            Ok(CitySearchHit {
                city_id: row.get(0)?,
                name_ar: row.get(1)?,
                name_en: row.get(2)?,
                country_en: row.get(3)?,
                lat: row.get(4)?,
                lng: row.get(5)?,
                timezone: row.get(6)?,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn save_progress(&self, progress: &UserProgress) -> CoreResult<()> {
        Self::validate_page(progress.page)?;
        Self::validate_ayah_opt(progress.ayah_number)?;
        self.user.execute(
            "INSERT INTO user_progress (uuid, page, line_number, surah, ayah_number, updated_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6)
             ON CONFLICT(uuid) DO UPDATE SET
               page = excluded.page,
               line_number = excluded.line_number,
               surah = excluded.surah,
               ayah_number = excluded.ayah_number,
               updated_at = excluded.updated_at",
            params![
                progress.uuid,
                progress.page,
                progress.line_number,
                progress.surah,
                progress.ayah_number,
                progress.updated_at
            ],
        )?;
        Ok(())
    }

    fn get_progress(&self) -> CoreResult<Option<UserProgress>> {
        self.user
            .query_row(
                "SELECT uuid, page, line_number, surah, ayah_number, updated_at
                 FROM user_progress ORDER BY updated_at DESC LIMIT 1",
                [],
                |row| {
                    Ok(UserProgress {
                        uuid: row.get(0)?,
                        page: row.get(1)?,
                        line_number: row.get(2)?,
                        surah: row.get(3)?,
                        ayah_number: row.get(4)?,
                        updated_at: row.get(5)?,
                    })
                },
            )
            .optional()
            .map_err(CoreError::from)
    }

    fn upsert_bookmark(&self, b: &BookmarkRecord) -> CoreResult<()> {
        Self::validate_page(b.page)?;
        Self::validate_ayah_opt(b.ayah_number)?;
        self.user.execute(
            "INSERT INTO bookmarks (uuid, page, line_number, ayah_number, label_ar, created_at, updated_at, deleted)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)
             ON CONFLICT(uuid) DO UPDATE SET
               page = excluded.page,
               line_number = excluded.line_number,
               ayah_number = excluded.ayah_number,
               label_ar = excluded.label_ar,
               updated_at = excluded.updated_at,
               deleted = excluded.deleted",
            params![
                b.uuid,
                b.page,
                b.line_number,
                b.ayah_number,
                b.label_ar,
                b.created_at,
                b.updated_at,
                i32::from(b.deleted)
            ],
        )?;
        Ok(())
    }

    fn list_bookmarks(&self) -> CoreResult<Vec<BookmarkRecord>> {
        let mut stmt = self.user.prepare(
            "SELECT uuid, page, line_number, ayah_number, label_ar, created_at, updated_at, deleted
             FROM bookmarks WHERE deleted = 0 ORDER BY updated_at DESC",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(BookmarkRecord {
                uuid: row.get(0)?,
                page: row.get(1)?,
                line_number: row.get(2)?,
                ayah_number: row.get(3)?,
                label_ar: row.get(4)?,
                created_at: row.get(5)?,
                updated_at: row.get(6)?,
                deleted: row.get::<_, i32>(7)? != 0,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn upsert_ayah_note(&self, note: &AyahNoteRecord) -> CoreResult<()> {
        if !(1..=114).contains(&note.surah_number) || note.ayah_number == 0 {
            return Err(CoreError::InvalidInput(format!(
                "invalid surah:ayah {}:{}",
                note.surah_number, note.ayah_number
            )));
        }
        Self::validate_page(note.page_number)?;
        let trimmed = note.text.trim();
        if trimmed.is_empty() {
            return Err(CoreError::InvalidInput("ayah note text must not be empty".into()));
        }
        let id = if note.id.trim().is_empty() {
            format!("{}:{}", note.surah_number, note.ayah_number)
        } else {
            note.id.trim().to_string()
        };
        self.user.execute(
            "INSERT INTO ayah_notes (id, surah_number, ayah_number, page_number, text, created_at_ms, updated_at_ms)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
             ON CONFLICT(surah_number, ayah_number) DO UPDATE SET
               id = excluded.id,
               page_number = excluded.page_number,
               text = excluded.text,
               updated_at_ms = excluded.updated_at_ms",
            params![
                id,
                note.surah_number,
                note.ayah_number,
                note.page_number,
                trimmed,
                note.created_at_ms,
                note.updated_at_ms
            ],
        )?;
        Ok(())
    }

    fn delete_ayah_note(&self, surah_number: u32, ayah_number: u32) -> CoreResult<bool> {
        if !(1..=114).contains(&surah_number) || ayah_number == 0 {
            return Err(CoreError::InvalidInput(format!(
                "invalid surah:ayah {surah_number}:{ayah_number}"
            )));
        }
        let affected = self.user.execute(
            "DELETE FROM ayah_notes WHERE surah_number = ?1 AND ayah_number = ?2",
            params![surah_number, ayah_number],
        )?;
        Ok(affected > 0)
    }

    fn list_ayah_notes(&self) -> CoreResult<Vec<AyahNoteRecord>> {
        let mut stmt = self.user.prepare(
            "SELECT id, surah_number, ayah_number, page_number, text, created_at_ms, updated_at_ms
             FROM ayah_notes ORDER BY surah_number ASC, ayah_number ASC",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(AyahNoteRecord {
                id: row.get(0)?,
                surah_number: row.get(1)?,
                ayah_number: row.get(2)?,
                page_number: row.get(3)?,
                text: row.get(4)?,
                created_at_ms: row.get(5)?,
                updated_at_ms: row.get(6)?,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn upsert_ayah_highlight(&self, h: &AyahHighlightRecord) -> CoreResult<()> {
        if !(1..=114).contains(&h.surah_number) || h.ayah_number == 0 {
            return Err(CoreError::InvalidInput(format!(
                "invalid surah:ayah {}:{}",
                h.surah_number, h.ayah_number
            )));
        }
        Self::validate_page(h.page_number)?;
        let id = if h.id.trim().is_empty() {
            format!("{}:{}", h.surah_number, h.ayah_number)
        } else {
            h.id.trim().to_string()
        };
        self.user.execute(
            "INSERT INTO ayah_highlights (id, surah_number, ayah_number, page_number, color_key, created_at_ms, updated_at_ms)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
             ON CONFLICT(surah_number, ayah_number) DO UPDATE SET
               id = excluded.id,
               page_number = excluded.page_number,
               color_key = excluded.color_key,
               updated_at_ms = excluded.updated_at_ms",
            params![
                id,
                h.surah_number,
                h.ayah_number,
                h.page_number,
                h.color_key,
                h.created_at_ms,
                h.updated_at_ms
            ],
        )?;
        Ok(())
    }

    fn list_ayah_highlights(&self) -> CoreResult<Vec<AyahHighlightRecord>> {
        let mut stmt = self.user.prepare(
            "SELECT id, surah_number, ayah_number, page_number, color_key, created_at_ms, updated_at_ms
             FROM ayah_highlights ORDER BY surah_number ASC, ayah_number ASC",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(AyahHighlightRecord {
                id: row.get(0)?,
                surah_number: row.get(1)?,
                ayah_number: row.get(2)?,
                page_number: row.get(3)?,
                color_key: row.get(4)?,
                created_at_ms: row.get(5)?,
                updated_at_ms: row.get(6)?,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }

    fn set_preference(&self, key: &str, value_json: &str, updated_at_ms: i64) -> CoreResult<()> {
        if key.trim().is_empty() {
            return Err(CoreError::InvalidInput("preference key must not be empty".into()));
        }
        self.user.execute(
            "INSERT INTO user_preferences (key, value_json, updated_at_ms) VALUES (?1, ?2, ?3)
             ON CONFLICT(key) DO UPDATE SET value_json = excluded.value_json, updated_at_ms = excluded.updated_at_ms",
            params![key, value_json, updated_at_ms],
        )?;
        Ok(())
    }

    fn get_preference(&self, key: &str) -> CoreResult<Option<String>> {
        self.user
            .query_row(
                "SELECT value_json FROM user_preferences WHERE key = ?1",
                params![key],
                |row| row.get(0),
            )
            .optional()
            .map_err(CoreError::from)
    }

    fn set_setting(&self, key: &str, value_json: &str, updated_at: i64) -> CoreResult<()> {
        self.user.execute(
            "INSERT INTO user_settings (key, value, updated_at) VALUES (?1, ?2, ?3)
             ON CONFLICT(key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
            params![key, value_json, updated_at],
        )?;
        Ok(())
    }

    fn get_setting(&self, key: &str) -> CoreResult<Option<String>> {
        self.user
            .query_row(
                "SELECT value FROM user_settings WHERE key = ?1",
                params![key],
                |row| row.get(0),
            )
            .optional()
            .map_err(CoreError::from)
    }

    fn log_salah(&self, entry: &SalahLogEntry) -> CoreResult<()> {
        self.user.execute(
            "INSERT INTO salah_log (uuid, day_key, prayer_name, status, logged_at, updated_at, deleted)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
             ON CONFLICT(uuid) DO UPDATE SET
               status = excluded.status,
               logged_at = excluded.logged_at,
               updated_at = excluded.updated_at,
               deleted = excluded.deleted",
            params![
                entry.uuid,
                entry.day_key,
                entry.prayer_name.as_str(),
                entry.status.as_str(),
                entry.logged_at,
                entry.updated_at,
                i32::from(entry.deleted)
            ],
        )?;
        Ok(())
    }

    fn list_salah_log(&self, day_key: &str) -> CoreResult<Vec<SalahLogEntry>> {
        let mut stmt = self.user.prepare(
            "SELECT uuid, day_key, prayer_name, status, logged_at, updated_at, deleted
             FROM salah_log WHERE day_key = ?1 AND deleted = 0 ORDER BY logged_at ASC",
        )?;
        let rows = stmt.query_map(params![day_key], |row| {
            Ok((
                row.get::<_, String>(0)?,
                row.get::<_, String>(1)?,
                row.get::<_, String>(2)?,
                row.get::<_, String>(3)?,
                row.get::<_, i64>(4)?,
                row.get::<_, i64>(5)?,
                row.get::<_, i32>(6)? != 0,
            ))
        })?;
        let mut out = Vec::new();
        for item in rows {
            let (uuid, day_key, name_s, status_s, logged_at, updated_at, deleted) = item?;
            out.push(SalahLogEntry {
                uuid,
                day_key,
                prayer_name: SalahName::parse(&name_s)?,
                status: SalahStatus::parse(&status_s)?,
                logged_at,
                updated_at,
                deleted,
            });
        }
        Ok(out)
    }

    fn upsert_exemption_range(&self, range: &ExemptionRange) -> CoreResult<()> {
        if range.uuid.trim().is_empty() || range.start_date.trim().is_empty() {
            return Err(CoreError::InvalidInput(
                "exemption range uuid and start_date must not be empty".into(),
            ));
        }
        self.user.execute(
            "INSERT INTO exemption_ranges (uuid, start_date, end_date, reason, created_at, updated_at, deleted)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
             ON CONFLICT(uuid) DO UPDATE SET
               start_date = excluded.start_date,
               end_date = excluded.end_date,
               reason = excluded.reason,
               updated_at = excluded.updated_at,
               deleted = excluded.deleted",
            params![
                range.uuid,
                range.start_date,
                range.end_date,
                range.reason,
                range.created_at,
                range.updated_at,
                i32::from(range.deleted)
            ],
        )?;
        Ok(())
    }

    fn list_exemption_ranges(&self) -> CoreResult<Vec<ExemptionRange>> {
        let mut stmt = self.user.prepare(
            "SELECT uuid, start_date, end_date, reason, created_at, updated_at, deleted
             FROM exemption_ranges WHERE deleted = 0 ORDER BY start_date ASC",
        )?;
        let rows = stmt.query_map([], |row| {
            Ok(ExemptionRange {
                uuid: row.get(0)?,
                start_date: row.get(1)?,
                end_date: row.get(2)?,
                reason: row.get(3)?,
                created_at: row.get(4)?,
                updated_at: row.get(5)?,
                deleted: row.get::<_, i32>(6)? != 0,
            })
        })?;
        rows.collect::<Result<Vec<_>, _>>().map_err(CoreError::from)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn get_mushaf_page_resolves_continuation_line_ayah_number_from_words() {
        let dir = tempfile::tempdir().expect("tempdir");
        let (content_path, user_path) = (dir.path().join("content.db"), dir.path().join("user.db"));
        {
            let conn = Connection::open(&content_path).expect("open content db");
            conn.execute_batch(CONTENT_SCHEMA_SQL).expect("init schema");
            conn.execute_batch(
                "INSERT INTO surahs (number, name_ar, name_en, name_translit, revelation_type, ayah_count, start_page, bismillah_rendered)
                 VALUES (2, 'البقرة', 'Al-Baqarah', 'Al-Baqarah', 'madinah', 286, 2, 1);
                 INSERT INTO mushaf_pages (page_number, line_count, juz_start, hizb_start, surah_start, ayah_start)
                 VALUES (2, 15, 1, 1, 2, 8);
                 INSERT INTO ayahs (ayah_number, surah, number_in_surah, page, juz, hizb_quarter, text_uthmani, text_imlaei)
                 VALUES (8, 2, 1, 2, 1, 1, 'الم', 'الم'), (9, 2, 2, 2, 1, 1, 'ذَٰلِكَ الْكِتَابُ', 'ذلك الكتاب');
                 INSERT INTO mushaf_lines (page_number, line_number, kind, ayah_number, surah, text_ar, glyphs_qpc)
                 VALUES (2, 1, 'surah_name', NULL, 2, 'سورة البقرة', ''),
                        (2, 2, 'text', 8, 2, 'الم', 'g1'),
                        (2, 3, 'text', NULL, 2, 'ذَٰلِكَ الْكِتَابُ', '');
                 INSERT INTO mushaf_words (word_id, surah, ayah_number, word_seq, page_number, line_number, line_position, text_uthmani, glyphs_qpc)
                 VALUES (1, 2, 9, 1, 2, 3, 1, 'ذَٰلِكَ', 'g2'), (2, 2, 9, 2, 2, 3, 2, 'الْكِتَابُ', 'g3');",
            )
            .expect("seed page");
        }
        let storage = SqliteStorage::open(&content_path, &user_path).expect("open storage");
        let page = storage.get_mushaf_page(2).expect("get_mushaf_page");
        assert_eq!(page.lines.len(), 3);
        assert_eq!(page.lines[0].ayah_number, None);
        assert_eq!(page.lines[1].ayah_number, Some(8));
        assert_eq!(page.lines[2].ayah_number, Some(9));
    }
}
