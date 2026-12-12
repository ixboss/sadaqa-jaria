//! Frozen `.sadaqa` v1 deterministic export and ACID SQLite transactional restore.

use crate::storage::SqliteStorage;
use crate::{CoreResult, SalahName, SalahStatus};
use rusqlite::{OptionalExtension, params};
use std::collections::BTreeMap;
use std::time::{SystemTime, UNIX_EPOCH};

pub use crate::backup_types::{
    BackupAyahHighlightV1, BackupAyahNoteV1, BackupBookmarkV1, BackupExemptionRangeV1,
    BackupKhatmahPlanV1, BackupPreferencesV1, BackupSalahEntryV1, MAX_BACKUP_PAYLOAD_BYTES,
    SADAQA_BACKUP_FORMAT, SADAQA_BACKUP_SCHEMA_VERSION, SadaqaBackupEnvelopeV1,
    SadaqaBackupPayloadV1, compute_payload_sha256, validate_sadaqa_backup_v1,
};

const PREF_ARABIC_DIGITS: &str = "useArabicIndicDigits";
const PREF_HIJRI_OFFSET: &str = "hijriOffsetDays";
const PREF_HIJRI_MAGHRIB: &str = "hijriMaghribRollover";

fn now_epoch_ms() -> i64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0)
}

/// Export a deterministic `.sadaqa` v1 JSON backup from `user.db` at the current UTC timestamp.
pub fn export_sadaqa_backup_v1(storage: &SqliteStorage) -> CoreResult<String> {
    export_sadaqa_backup_v1_at(storage, now_epoch_ms())
}

/// Export a deterministic `.sadaqa` v1 JSON backup from `user.db` with an explicit timestamp.
pub fn export_sadaqa_backup_v1_at(
    storage: &SqliteStorage,
    exported_at_ms: i64,
) -> CoreResult<String> {
    let conn = storage.user_conn();

    let mut bm_stmt = conn.prepare(
        "SELECT uuid, page, line_number, ayah_number, label_ar, created_at, updated_at, deleted
         FROM bookmarks WHERE deleted = 0 ORDER BY uuid ASC",
    )?;
    let bookmarks = bm_stmt
        .query_map([], |r| {
            Ok(BackupBookmarkV1 {
                uuid: r.get(0)?,
                page: r.get(1)?,
                line_number: r.get(2)?,
                ayah_number: r.get(3)?,
                label_ar: r.get(4)?,
                created_at: r.get(5)?,
                updated_at: r.get(6)?,
                deleted: r.get::<_, i32>(7)? != 0,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;

    let mut salah_stmt = conn.prepare(
        "SELECT uuid, day_key, prayer_name, status, logged_at, updated_at, deleted
         FROM salah_log WHERE deleted = 0 ORDER BY day_key ASC, uuid ASC",
    )?;
    let salah_rows = salah_stmt
        .query_map([], |r| {
            Ok((
                r.get::<_, String>(0)?,
                r.get::<_, String>(1)?,
                r.get::<_, String>(2)?,
                r.get::<_, String>(3)?,
                r.get::<_, i64>(4)?,
                r.get::<_, i64>(5)?,
                r.get::<_, i32>(6)? != 0,
            ))
        })?
        .collect::<Result<Vec<_>, _>>()?;
    let mut salah_log = Vec::with_capacity(salah_rows.len());
    for (uuid, day_key, name_s, status_s, logged_at, updated_at, deleted) in salah_rows {
        salah_log.push(BackupSalahEntryV1 {
            uuid,
            day_key,
            prayer_name: SalahName::parse(&name_s)?,
            status: SalahStatus::parse(&status_s)?,
            logged_at,
            updated_at,
            deleted,
        });
    }

    let mut notes_stmt = conn.prepare(
        "SELECT id, surah_number, ayah_number, page_number, text, created_at_ms, updated_at_ms
         FROM ayah_notes ORDER BY surah_number ASC, ayah_number ASC",
    )?;
    let ayah_notes = notes_stmt
        .query_map([], |r| {
            Ok(BackupAyahNoteV1 {
                id: r.get(0)?,
                surah_number: r.get(1)?,
                ayah_number: r.get(2)?,
                page_number: r.get(3)?,
                text: r.get(4)?,
                created_at: r.get(5)?,
                updated_at: r.get(6)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;

    let mut hl_stmt = conn.prepare(
        "SELECT id, surah_number, ayah_number, page_number, color_key, created_at_ms, updated_at_ms
         FROM ayah_highlights ORDER BY surah_number ASC, ayah_number ASC",
    )?;
    let ayah_highlights = hl_stmt
        .query_map([], |r| {
            Ok(BackupAyahHighlightV1 {
                id: r.get(0)?,
                surah_number: r.get(1)?,
                ayah_number: r.get(2)?,
                page_number: r.get(3)?,
                color_key: r.get(4)?,
                created_at: r.get(5)?,
                updated_at: r.get(6)?,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;

    let mut ex_stmt = conn.prepare(
        "SELECT uuid, start_date, end_date, reason, created_at, updated_at, deleted
         FROM exemption_ranges WHERE deleted = 0 ORDER BY start_date ASC, uuid ASC",
    )?;
    let exemption_ranges = ex_stmt
        .query_map([], |r| {
            Ok(BackupExemptionRangeV1 {
                uuid: r.get(0)?,
                start_date: r.get(1)?,
                end_date: r.get(2)?,
                reason: r.get(3)?,
                created_at: r.get(4)?,
                updated_at: r.get(5)?,
                deleted: r.get::<_, i32>(6)? != 0,
            })
        })?
        .collect::<Result<Vec<_>, _>>()?;

    let khatmah = conn
        .query_row(
            "SELECT khatmah_target_days, khatmah_completed_pages
             FROM reading_progress WHERE id = 'default'",
            [],
            |r| {
                Ok(BackupKhatmahPlanV1 {
                    target_days: r.get(0)?,
                    completed_pages: r.get(1)?,
                })
            },
        )
        .optional()?
        .unwrap_or(BackupKhatmahPlanV1 {
            target_days: 30,
            completed_pages: 0,
        });

    let mut pref_stmt =
        conn.prepare("SELECT key, value_json FROM user_preferences ORDER BY key ASC")?;
    let pref_rows = pref_stmt
        .query_map([], |r| Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?)))?
        .collect::<Result<Vec<_>, _>>()?;

    let mut use_arabic_indic_digits = false;
    let mut hijri_offset_days = 0i32;
    let mut hijri_maghrib_rollover = true;
    let mut extra_prefs = BTreeMap::new();
    for (k, v) in pref_rows {
        match k.as_str() {
            PREF_ARABIC_DIGITS => {
                use_arabic_indic_digits = serde_json::from_str::<bool>(&v).unwrap_or(false);
            }
            PREF_HIJRI_OFFSET => {
                hijri_offset_days = serde_json::from_str::<i32>(&v).unwrap_or(0).clamp(-3, 3);
            }
            PREF_HIJRI_MAGHRIB => {
                hijri_maghrib_rollover = serde_json::from_str::<bool>(&v).unwrap_or(true);
            }
            _ => {
                extra_prefs.insert(k, v);
            }
        }
    }

    let payload = SadaqaBackupPayloadV1 {
        exported_at_ms,
        bookmarks,
        salah_log,
        khatmah,
        preferences: BackupPreferencesV1 {
            use_arabic_indic_digits,
            hijri_offset_days,
            hijri_maghrib_rollover,
        },
        ayah_notes: Some(ayah_notes),
        ayah_highlights: (!ayah_highlights.is_empty()).then_some(ayah_highlights),
        exemption_ranges: (!exemption_ranges.is_empty()).then_some(exemption_ranges),
        extra_preferences: (!extra_prefs.is_empty()).then_some(extra_prefs),
    };

    let sha256 = compute_payload_sha256(&payload)?;
    let envelope = SadaqaBackupEnvelopeV1 {
        format: SADAQA_BACKUP_FORMAT.to_string(),
        schema_version: SADAQA_BACKUP_SCHEMA_VERSION,
        sha256,
        payload,
    };
    let canonical = serde_json::to_value(&envelope)?;
    Ok(serde_json::to_string_pretty(&canonical)?)
}

/// Validate and atomically restore a `.sadaqa` v1 backup into `user.db`.
/// Any error rolls back the entire SQLite transaction, leaving existing data untouched.
pub fn restore_sadaqa_backup_v1(
    storage: &mut SqliteStorage,
    raw_json: &str,
) -> CoreResult<SadaqaBackupEnvelopeV1> {
    restore_sadaqa_backup_v1_with_hook(storage, raw_json, None)
}

/// Transactional restore with an optional pre-commit hook to verify rollback behavior.
pub fn restore_sadaqa_backup_v1_with_hook(
    storage: &mut SqliteStorage,
    raw_json: &str,
    on_before_commit: Option<&dyn Fn() -> CoreResult<()>>,
) -> CoreResult<SadaqaBackupEnvelopeV1> {
    let envelope = validate_sadaqa_backup_v1(raw_json)?;
    let payload = &envelope.payload;
    let tx = storage.user_conn_mut().transaction()?;

    tx.execute("DELETE FROM bookmarks", [])?;
    for bm in &payload.bookmarks {
        tx.execute(
            "INSERT INTO bookmarks (uuid, page, line_number, ayah_number, label_ar, created_at, updated_at, deleted)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8)",
            params![
                bm.uuid,
                bm.page,
                bm.line_number,
                bm.ayah_number,
                bm.label_ar,
                bm.created_at,
                bm.updated_at,
                i32::from(bm.deleted)
            ],
        )?;
    }

    tx.execute("DELETE FROM salah_log", [])?;
    for entry in &payload.salah_log {
        tx.execute(
            "INSERT INTO salah_log (uuid, day_key, prayer_name, status, logged_at, updated_at, deleted)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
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
    }

    tx.execute("DELETE FROM ayah_notes", [])?;
    if let Some(notes) = &payload.ayah_notes {
        for note in notes {
            tx.execute(
                "INSERT INTO ayah_notes (id, surah_number, ayah_number, page_number, text, created_at_ms, updated_at_ms)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
                params![
                    note.id,
                    note.surah_number,
                    note.ayah_number,
                    note.page_number,
                    note.text.trim(),
                    note.created_at,
                    note.updated_at
                ],
            )?;
        }
    }

    tx.execute("DELETE FROM ayah_highlights", [])?;
    if let Some(highlights) = &payload.ayah_highlights {
        for hl in highlights {
            tx.execute(
                "INSERT INTO ayah_highlights (id, surah_number, ayah_number, page_number, color_key, created_at_ms, updated_at_ms)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
                params![
                    hl.id,
                    hl.surah_number,
                    hl.ayah_number,
                    hl.page_number,
                    hl.color_key,
                    hl.created_at,
                    hl.updated_at
                ],
            )?;
        }
    }

    tx.execute("DELETE FROM exemption_ranges", [])?;
    if let Some(ranges) = &payload.exemption_ranges {
        for r in ranges {
            tx.execute(
                "INSERT INTO exemption_ranges (uuid, start_date, end_date, reason, created_at, updated_at, deleted)
                 VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)",
                params![
                    r.uuid,
                    r.start_date,
                    r.end_date,
                    r.reason,
                    r.created_at,
                    r.updated_at,
                    i32::from(r.deleted)
                ],
            )?;
        }
    }

    let current_page = payload.khatmah.completed_pages.clamp(1, 604);
    tx.execute(
        "INSERT INTO reading_progress (id, current_page, daily_wird_pages, khatmah_target_days, khatmah_completed_pages, updated_at_ms)
         VALUES ('default', ?1, 20, ?2, ?3, ?4)
         ON CONFLICT(id) DO UPDATE SET
           current_page = excluded.current_page,
           khatmah_target_days = excluded.khatmah_target_days,
           khatmah_completed_pages = excluded.khatmah_completed_pages,
           updated_at_ms = excluded.updated_at_ms",
        params![
            current_page,
            payload.khatmah.target_days,
            payload.khatmah.completed_pages,
            payload.exported_at_ms
        ],
    )?;

    tx.execute("DELETE FROM user_preferences", [])?;
    let prefs_pairs = [
        (
            PREF_ARABIC_DIGITS,
            serde_json::to_string(&payload.preferences.use_arabic_indic_digits)?,
        ),
        (
            PREF_HIJRI_OFFSET,
            serde_json::to_string(&payload.preferences.hijri_offset_days.clamp(-3, 3))?,
        ),
        (
            PREF_HIJRI_MAGHRIB,
            serde_json::to_string(&payload.preferences.hijri_maghrib_rollover)?,
        ),
    ];
    for (k, v) in prefs_pairs {
        tx.execute(
            "INSERT INTO user_preferences (key, value_json, updated_at_ms) VALUES (?1, ?2, ?3)",
            params![k, v, payload.exported_at_ms],
        )?;
    }
    if let Some(extra) = &payload.extra_preferences {
        for (k, v) in extra {
            if !matches!(
                k.as_str(),
                PREF_ARABIC_DIGITS | PREF_HIJRI_OFFSET | PREF_HIJRI_MAGHRIB
            ) {
                tx.execute(
                    "INSERT INTO user_preferences (key, value_json, updated_at_ms) VALUES (?1, ?2, ?3)",
                    params![k, v, payload.exported_at_ms],
                )?;
            }
        }
    }

    let counts_json = serde_json::json!({
        "bookmarks": payload.bookmarks.len(),
        "salah_log": payload.salah_log.len(),
        "ayah_notes": payload.ayah_notes.as_ref().map_or(0, Vec::len),
        "ayah_highlights": payload.ayah_highlights.as_ref().map_or(0, Vec::len),
        "exemption_ranges": payload.exemption_ranges.as_ref().map_or(0, Vec::len),
    })
    .to_string();
    tx.execute(
        "INSERT INTO backup_log (direction, mode, format_version, counts_json, created_at)
         VALUES ('import', 'replace', 1, ?1, ?2)",
        params![counts_json, payload.exported_at_ms],
    )?;

    if let Some(hook) = on_before_commit {
        hook()?;
    }

    tx.commit()?;
    Ok(envelope)
}
