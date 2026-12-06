//! Split SQLite storage (`content.db` RO + `user.db` RW WAL) implementation.

use crate::search::fts_query;
use crate::{CoreError, CoreResult};
use rusqlite::{Connection, OpenFlags, OptionalExtension, params};
use std::fs;
use std::path::Path;

pub use crate::storage_models::{
    AthkarSearchHit, AyahRecord, AyahSearchHit, BookmarkRecord, CitySearchHit, ExemptionRange,
    SalahLogEntry, SalahName, SalahStatus, StoragePort, SurahRecord, UserProgress,
    WidgetPrayerItem, WidgetSnapshot, read_widget_snapshot_json, write_widget_snapshot_json,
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
