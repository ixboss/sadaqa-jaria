use rusqlite::Connection;
use sadaqa_core::ffi::{FfiAyahNoteRecord, SadaqaCore};
use sadaqa_core::{
    AyahHighlightRecord, AyahNoteRecord, BookmarkRecord, CONTENT_SCHEMA_SQL, CoreError,
    ExemptionRange, SalahLogEntry, SalahName, SalahStatus, SqliteStorage, StoragePort,
    USER_SCHEMA_SQL, export_sadaqa_backup_v1_at, restore_sadaqa_backup_v1,
    restore_sadaqa_backup_v1_with_hook, validate_sadaqa_backup_v1,
};
use std::path::Path;
use tempfile::TempDir;

const GOLDEN_FULL_JSON: &str = include_str!("golden/sadaqa_backup_v1_full.json");
const GOLDEN_LEGACY_NO_NOTES_JSON: &str =
    include_str!("golden/sadaqa_backup_v1_legacy_no_notes.json");

fn open_fresh_storage(dir: &Path, name: &str) -> SqliteStorage {
    let content_path = dir.join(format!("{name}_content.db"));
    let user_path = dir.join(format!("{name}_user.db"));
    {
        let conn = Connection::open(&content_path).expect("create content.db");
        conn.execute_batch(CONTENT_SCHEMA_SQL)
            .expect("apply content schema");
    }
    SqliteStorage::open(&content_path, &user_path).expect("open SqliteStorage")
}

#[test]
fn user_schema_is_wal_versioned_and_idempotent() {
    let dir = TempDir::new().expect("tempdir");
    let storage = open_fresh_storage(dir.path(), "schema");

    // Re-applying USER_SCHEMA_SQL must be 100% idempotent
    storage
        .user_conn()
        .execute_batch(USER_SCHEMA_SQL)
        .expect("idempotent schema re-apply");

    let journal_mode: String = storage
        .user_conn()
        .query_row("PRAGMA journal_mode", [], |r| r.get(0))
        .expect("query journal_mode");
    assert_eq!(journal_mode.to_ascii_lowercase(), "wal");

    let version: u32 = storage
        .user_conn()
        .query_row("SELECT MAX(version) FROM schema_version", [], |r| r.get(0))
        .expect("query schema_version");
    assert_eq!(version, 1);

    for table in [
        "bookmarks",
        "ayah_highlights",
        "ayah_notes",
        "reading_progress",
        "tasbih_state",
        "personal_duas",
        "user_preferences",
        "salah_log",
        "exemption_ranges",
    ] {
        let exists: i64 = storage
            .user_conn()
            .query_row(
                "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name=?1",
                [table],
                |r| r.get(0),
            )
            .expect("check table existence");
        assert_eq!(exists, 1, "expected table {table} to exist in user.db");
    }
}

#[test]
fn golden_full_roundtrip_preserves_all_state_identically() {
    let dir = TempDir::new().expect("tempdir");
    let mut storage_a = open_fresh_storage(dir.path(), "full_a");

    let envelope = restore_sadaqa_backup_v1(&mut storage_a, GOLDEN_FULL_JSON)
        .expect("restore golden full fixture");
    assert_eq!(envelope.format, "sadaqa");
    assert_eq!(envelope.schema_version, 1);

    // Export from storage_a at same timestamp and verify byte-for-byte match with golden JSON
    let exported = export_sadaqa_backup_v1_at(&storage_a, envelope.payload.exported_at_ms)
        .expect("export from storage_a");
    assert_eq!(exported.trim(), GOLDEN_FULL_JSON.trim());

    // Restore exported JSON into a brand new storage_b and compare every domain table
    let mut storage_b = open_fresh_storage(dir.path(), "full_b");
    restore_sadaqa_backup_v1(&mut storage_b, &exported).expect("restore into storage_b");

    assert_eq!(
        storage_a.list_bookmarks().expect("a bookmarks"),
        storage_b.list_bookmarks().expect("b bookmarks")
    );
    assert_eq!(storage_b.list_bookmarks().expect("b bookmarks").len(), 1);

    assert_eq!(
        storage_a.list_ayah_highlights().expect("a highlights"),
        storage_b.list_ayah_highlights().expect("b highlights")
    );
    assert_eq!(
        storage_b.list_ayah_highlights().expect("b highlights").len(),
        1
    );

    assert_eq!(
        storage_a.list_ayah_notes().expect("a notes"),
        storage_b.list_ayah_notes().expect("b notes")
    );
    let notes = storage_b.list_ayah_notes().expect("b notes");
    assert_eq!(notes.len(), 1);
    assert_eq!(notes[0].surah_number, 2);
    assert_eq!(notes[0].ayah_number, 255);
    assert_eq!(notes[0].page_number, 42);

    assert_eq!(
        storage_a
            .list_salah_log("2026-04-01")
            .expect("a salah"),
        storage_b
            .list_salah_log("2026-04-01")
            .expect("b salah")
    );
    assert_eq!(
        storage_b.list_salah_log("2026-04-01").expect("b salah").len(),
        2
    );

    assert_eq!(
        storage_a.list_exemption_ranges().expect("a exemptions"),
        storage_b.list_exemption_ranges().expect("b exemptions")
    );
    assert_eq!(
        storage_b
            .list_exemption_ranges()
            .expect("b exemptions")
            .len(),
        1
    );

    assert_eq!(
        storage_b
            .get_preference("useArabicIndicDigits")
            .expect("pref digits"),
        Some("true".to_string())
    );
    assert_eq!(
        storage_b
            .get_preference("hijriOffsetDays")
            .expect("pref offset"),
        Some("-1".to_string())
    );
    assert_eq!(
        storage_b
            .get_preference("audioPlaybackSpeed")
            .expect("pref extra"),
        Some("1.25".to_string())
    );
}

#[test]
fn golden_legacy_v1_without_ayah_notes_restores_with_empty_notes() {
    let dir = TempDir::new().expect("tempdir");
    let mut storage = open_fresh_storage(dir.path(), "legacy");

    // Pre-populate a note to verify legacy restore clears notes cleanly
    storage
        .upsert_ayah_note(&AyahNoteRecord {
            id: "1:1".into(),
            surah_number: 1,
            ayah_number: 1,
            page_number: 1,
            text: "pre-existing note".into(),
            created_at_ms: 100,
            updated_at_ms: 100,
        })
        .expect("seed pre-existing note");

    let env = restore_sadaqa_backup_v1(&mut storage, GOLDEN_LEGACY_NO_NOTES_JSON)
        .expect("restore legacy fixture without ayahNotes");
    assert!(env.payload.ayah_notes.is_none());
    assert!(storage.list_ayah_notes().expect("list notes").is_empty());
    assert_eq!(storage.list_bookmarks().expect("list bookmarks").len(), 1);
    assert_eq!(
        storage
            .list_salah_log("2026-03-20")
            .expect("list salah")
            .len(),
        1
    );
}

#[test]
fn corrupted_malformed_xss_and_mid_tx_error_roll_back_leaving_db_untouched() {
    let dir = TempDir::new().expect("tempdir");
    let mut storage = open_fresh_storage(dir.path(), "rollback");

    let original_bm = BookmarkRecord {
        uuid: "keep-me-bm".into(),
        page: 18,
        line_number: Some(3),
        ayah_number: Some(120),
        label_ar: Some("سورة البقرة".into()),
        created_at: 1000,
        updated_at: 1000,
        deleted: false,
    };
    let original_note = AyahNoteRecord {
        id: "18:10".into(),
        surah_number: 18,
        ayah_number: 10,
        page_number: 294,
        text: "ربنا آتنا من لدنك رحمة".into(),
        created_at_ms: 1000,
        updated_at_ms: 1000,
    };
    let original_hl = AyahHighlightRecord {
        id: "18:10".into(),
        surah_number: 18,
        ayah_number: 10,
        page_number: 294,
        color_key: "emerald".into(),
        created_at_ms: 1000,
        updated_at_ms: 1000,
    };
    let original_salah = SalahLogEntry {
        uuid: "keep-me-salah".into(),
        day_key: "2026-04-02".into(),
        prayer_name: SalahName::Asr,
        status: SalahStatus::Prayed,
        logged_at: 1000,
        updated_at: 1000,
        deleted: false,
    };
    let original_ex = ExemptionRange {
        uuid: "keep-me-ex".into(),
        start_date: "2026-04-01".into(),
        end_date: None,
        reason: Some("personal".into()),
        created_at: 1000,
        updated_at: 1000,
        deleted: false,
    };

    storage.upsert_bookmark(&original_bm).expect("seed bm");
    storage.upsert_ayah_note(&original_note).expect("seed note");
    storage
        .upsert_ayah_highlight(&original_hl)
        .expect("seed highlight");
    storage.log_salah(&original_salah).expect("seed salah");
    storage
        .upsert_exemption_range(&original_ex)
        .expect("seed exemption");

    // 1. Malformed JSON
    assert!(restore_sadaqa_backup_v1(&mut storage, "{not-valid-json").is_err());

    // 2. Corrupted SHA-256 checksum
    let tampered = GOLDEN_FULL_JSON.replace("آية الكرسي", "آية معدلة");
    assert!(restore_sadaqa_backup_v1(&mut storage, &tampered).is_err());

    // 3. XSS payload rejected
    let xss = GOLDEN_FULL_JSON.replace("آية الكرسي", "<script>alert(1)</script>");
    assert!(validate_sadaqa_backup_v1(&xss).is_err());

    // 4. Mid-transaction SQLite failure rolls back every DELETE/INSERT atomically
    let fail_hook = || Err(CoreError::InvalidInput("simulated mid-tx crash".into()));
    assert!(restore_sadaqa_backup_v1_with_hook(&mut storage, GOLDEN_FULL_JSON, Some(&fail_hook)).is_err());

    // Verify pre-existing user.db state is 100% untouched
    assert_eq!(storage.list_bookmarks().expect("bm"), vec![original_bm]);
    assert_eq!(storage.list_ayah_notes().expect("notes"), vec![original_note]);
    assert_eq!(
        storage.list_ayah_highlights().expect("hl"),
        vec![original_hl]
    );
    assert_eq!(
        storage.list_salah_log("2026-04-02").expect("salah"),
        vec![original_salah]
    );
    assert_eq!(
        storage.list_exemption_ranges().expect("ex"),
        vec![original_ex]
    );
}

#[test]
fn ffi_ayah_notes_and_backup_sync_roundtrip() {
    let dir = TempDir::new().expect("tempdir");
    let content_path = dir.path().join("content.db");
    let user_a = dir.path().join("user_a.db");
    let user_b = dir.path().join("user_b.db");
    {
        let conn = Connection::open(&content_path).expect("content.db");
        conn.execute_batch(CONTENT_SCHEMA_SQL)
            .expect("content schema");
    }

    let core_a = SadaqaCore::open(
        content_path.to_string_lossy().into_owned(),
        user_a.to_string_lossy().into_owned(),
    )
    .expect("open core_a");

    let note = FfiAyahNoteRecord {
        id: "2:286".into(),
        surah_number: 2,
        ayah_number: 286,
        page_number: 49,
        text: "لا يكلف الله نفسا إلا وسعها".into(),
        created_at_ms: 1_775_000_000_000,
        updated_at_ms: 1_775_000_000_000,
    };
    core_a.upsert_ayah_note(note.clone()).expect("upsert note");
    assert_eq!(core_a.list_ayah_notes().expect("list notes"), vec![note.clone()]);

    let exported = core_a.export_sadaqa_backup_v1().expect("export via FFI");

    let core_b = SadaqaCore::open(
        content_path.to_string_lossy().into_owned(),
        user_b.to_string_lossy().into_owned(),
    )
    .expect("open core_b");
    core_b
        .restore_sadaqa_backup_v1(exported)
        .expect("restore via FFI");
    assert_eq!(core_b.list_ayah_notes().expect("list notes b"), vec![note]);
    assert!(core_b.delete_ayah_note(2, 286).expect("delete note"));
    assert!(core_b.list_ayah_notes().expect("empty after delete").is_empty());
}
