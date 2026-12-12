//! Headless shared Rust core for Sadaqa Jaria.
//!
//! Strictly synchronous, FFI-friendly APIs (UniFFI bindings wired in Slice 1.2).
//! Owns the `content.db` (RO) / `user.db` (RW WAL) split, atomic
//! `widget_snapshot.json` writes, Batoul Apps Adhan v4.4.6 prayer/sunnah/Qibla
//! math, offline Umm al-Qura Hijri calendar, and 5-step Arabic FTS5 search.

pub mod alert_planner;
mod alert_planner_types;
pub mod audio_catalog;
pub mod backup;
mod backup_types;
pub mod ffi;
mod ffi_storage_types;
mod ffi_types;
pub mod hijri;
pub mod prayer;
mod prayer_format;
mod prayer_math;
mod prayer_polar;
mod prayer_types;
pub mod search;
mod sha256;
pub mod storage;
mod storage_models;
pub mod widget_snapshot;

uniffi::setup_scaffolding!();

use thiserror::Error;

/// Unified error type returned by all synchronous core operations.
#[derive(Debug, Error)]
pub enum CoreError {
    #[error("storage error: {0}")]
    Storage(#[from] rusqlite::Error),

    #[error("io error: {0}")]
    Io(#[from] std::io::Error),

    #[error("json error: {0}")]
    Json(#[from] serde_json::Error),

    #[error("invalid input: {0}")]
    InvalidInput(String),

    #[error("not found: {0}")]
    NotFound(String),

    #[error("invalid timezone: {0}")]
    Timezone(String),

    #[error("unresolved prayer time: {0}")]
    UnresolvedPrayerTime(String),
}

pub type CoreResult<T> = Result<T, CoreError>;

pub use alert_planner::{
    ALERT_PLAN_SCHEMA_VERSION, AlertKindV1, AlertPlanRequestV1, AlertPlanV1, AlertPreferencesV1,
    DEFAULT_HORIZON_DAYS, MAX_ALERT_SLOTS, MAX_HORIZON_DAYS, PRAYER_ID_PREFIX,
    PlannedAlertSlotV1, REMINDER_ID_PREFIX, is_managed_alert_id, plan_alerts_v1,
    plan_alerts_v1_json, prayer_name_key, stable_prayer_alert_id, stable_reminder_alert_id,
};
pub use audio_catalog::{
    AUDIO_CATALOG_SCHEMA_VERSION, AudioReciterV1, EVERYAYAH_BASE_URL, SURAH_AYAH_COUNTS,
    find_reciter_v1, list_reciters_v1, resolve_ayah_audio_path_v1, resolve_everyayah_url_v1,
    surah_ayah_count,
};
pub use backup::{
    BackupAyahHighlightV1, BackupAyahNoteV1, BackupBookmarkV1, BackupExemptionRangeV1,
    BackupKhatmahPlanV1, BackupPreferencesV1, BackupSalahEntryV1, MAX_BACKUP_PAYLOAD_BYTES,
    SADAQA_BACKUP_FORMAT, SADAQA_BACKUP_SCHEMA_VERSION, SadaqaBackupEnvelopeV1,
    SadaqaBackupPayloadV1, compute_payload_sha256, export_sadaqa_backup_v1,
    export_sadaqa_backup_v1_at, restore_sadaqa_backup_v1, restore_sadaqa_backup_v1_with_hook,
    validate_sadaqa_backup_v1,
};
pub use hijri::{
    HIJRI_OFFSET_MAX, HIJRI_OFFSET_MIN, HijriDate, clamp_hijri_offset, from_hijri, month_name_ar,
    to_hijri, to_hijri_for_instant, to_hijri_with_offset,
};
pub use prayer::{
    CalculationMethod, Coordinates, DayPrayerTimes, HighLatitudeRule, KAABA_LAT, KAABA_LNG, Madhab,
    NextPrayerInfo, PolarCircleResolution, PrayerAdjustments, PrayerConfig, PrayerName, Rounding,
    Shafaq, SunnahWindows, compute_prayer_times, compute_sunnah_windows, distance_to_kaaba_km,
    format_hm_12h, format_time_12h, next_prayer, qibla_bearing, to_12h, to_arabic_indic_digits,
};
pub use search::{fts_query, normalize_arabic, normalize_arabic_strict};
pub use storage::{
    AthkarGroupRecord, AthkarItemRecord, AthkarSearchHit, AyahHighlightRecord, AyahNoteRecord,
    AyahRecord, AyahSearchHit, AyahTafsirRecord, BookmarkRecord, CONTENT_SCHEMA_SQL, CitySearchHit,
    ExemptionRange, MushafAyahRecord, MushafLineRecord, MushafPageRecord, SalahLogEntry, SalahName,
    SalahStatus, SearchHitRecord, SqliteStorage, StoragePort, SurahRecord, USER_SCHEMA_SQL,
    UserProgress, WidgetPrayerItem, WidgetSnapshot, read_widget_snapshot_json,
    write_widget_snapshot_json,
};
pub use widget_snapshot::{
    DigitMode, WIDGET_SNAPSHOT_SCHEMA_VERSION, WidgetHijriDateV1, WidgetPrayerEntryV1,
    WidgetPreferencesV1, WidgetReadingProgressV1, WidgetSnapshotRequestV1, WidgetSnapshotV1,
    build_widget_snapshot_v1, build_widget_snapshot_v1_json, islamic_weekday_name_ar,
};
