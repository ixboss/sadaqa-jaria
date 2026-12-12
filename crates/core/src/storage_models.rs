//! FFI-friendly storage DTOs, `StoragePort` trait, and atomic `widget_snapshot.json` I/O.

use crate::prayer::PrayerName;
use crate::{CoreError, CoreResult};
use serde::{Deserialize, Serialize};
use std::fs::{self, File};
use std::io::Write;
use std::path::Path;
use std::time::{SystemTime, UNIX_EPOCH};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SurahRecord {
    pub number: u32,
    pub name_ar: String,
    pub name_en: String,
    pub name_translit: String,
    pub revelation_type: String,
    pub ayah_count: u32,
    pub start_page: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AyahRecord {
    pub ayah_number: u32,
    pub surah: u32,
    pub number_in_surah: u32,
    pub page: u32,
    pub juz: u32,
    pub text_uthmani: String,
    pub text_imlaei: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AyahSearchHit {
    pub ayah_number: u32,
    pub surah: u32,
    pub number_in_surah: u32,
    pub page: u32,
    pub text_uthmani: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AthkarSearchHit {
    pub item_id: String,
    pub category_id: String,
    pub text_ar: String,
    pub count_target: u32,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct CitySearchHit {
    pub city_id: i64,
    pub name_ar: String,
    pub name_en: String,
    pub country_en: String,
    pub lat: f64,
    pub lng: f64,
    pub timezone: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct UserProgress {
    pub uuid: String,
    pub page: u32,
    pub line_number: u32,
    pub surah: Option<u32>,
    pub ayah_number: Option<u32>,
    pub updated_at: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct BookmarkRecord {
    pub uuid: String,
    pub page: u32,
    pub line_number: Option<u32>,
    pub ayah_number: Option<u32>,
    pub label_ar: Option<String>,
    pub created_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AyahNoteRecord {
    pub id: String,
    pub surah_number: u32,
    pub ayah_number: u32,
    pub page_number: u32,
    pub text: String,
    pub created_at_ms: i64,
    pub updated_at_ms: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AyahHighlightRecord {
    pub id: String,
    pub surah_number: u32,
    pub ayah_number: u32,
    pub page_number: u32,
    pub color_key: String,
    pub created_at_ms: i64,
    pub updated_at_ms: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SalahName {
    Fajr,
    Dhuhr,
    Asr,
    Maghrib,
    Isha,
}

impl SalahName {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Fajr => "fajr",
            Self::Dhuhr => "dhuhr",
            Self::Asr => "asr",
            Self::Maghrib => "maghrib",
            Self::Isha => "isha",
        }
    }

    pub fn parse(s: &str) -> CoreResult<Self> {
        match s {
            "fajr" => Ok(Self::Fajr),
            "dhuhr" => Ok(Self::Dhuhr),
            "asr" => Ok(Self::Asr),
            "maghrib" => Ok(Self::Maghrib),
            "isha" => Ok(Self::Isha),
            other => Err(CoreError::InvalidInput(format!("invalid salah name: {other}"))),
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum SalahStatus {
    Prayed,
    Late,
    Missed,
    Exempt,
}

impl SalahStatus {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Prayed => "prayed",
            Self::Late => "late",
            Self::Missed => "missed",
            Self::Exempt => "exempt",
        }
    }

    pub fn parse(s: &str) -> CoreResult<Self> {
        match s {
            "prayed" => Ok(Self::Prayed),
            "late" => Ok(Self::Late),
            "missed" => Ok(Self::Missed),
            "exempt" => Ok(Self::Exempt),
            other => Err(CoreError::InvalidInput(format!("invalid salah status: {other}"))),
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SalahLogEntry {
    pub uuid: String,
    pub day_key: String,
    pub prayer_name: SalahName,
    pub status: SalahStatus,
    pub logged_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct ExemptionRange {
    pub uuid: String,
    pub start_date: String,
    pub end_date: Option<String>,
    pub reason: Option<String>,
    pub created_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetPrayerItem {
    pub name: PrayerName,
    pub at_ms: i64,
    pub formatted: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetSnapshot {
    pub schema_version: u32,
    pub generated_at_ms: i64,
    pub city_name: String,
    pub timezone: String,
    pub hijri_date_label: String,
    pub use_arabic_indic_digits: bool,
    pub next_prayer: PrayerName,
    pub next_prayer_at_ms: i64,
    pub next_prayer_formatted: String,
    pub prayers: Vec<WidgetPrayerItem>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct MushafLineRecord {
    pub line_number: u32,
    pub kind: String,
    pub surah: Option<u32>,
    pub ayah_number: Option<u32>,
    pub code_v1: String,
    pub text_qpc_hafs: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct MushafAyahRecord {
    pub ayah_number: u32,
    pub surah: u32,
    pub number_in_surah: u32,
    pub surah_name_ar: String,
    pub surah_name_en: String,
    pub page: u32,
    pub juz: u32,
    pub text_qpc_hafs: String,
    pub text_norm: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct MushafPageRecord {
    pub page_number: u32,
    pub juz: u32,
    pub hizb: u32,
    pub surah_headers: Vec<String>,
    pub lines: Vec<MushafLineRecord>,
    pub ayahs: Vec<MushafAyahRecord>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct AyahTafsirRecord {
    pub ayah_number: u32,
    pub surah: u32,
    pub number_in_surah: u32,
    pub tafsir_muyassar_ar: String,
    pub translation_en: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct AthkarGroupRecord {
    pub group_id: String,
    pub name_ar: String,
    pub name_en: String,
    pub icon: String,
    pub sort_order: u32,
    pub category_count: u32,
    pub item_count: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct AthkarItemRecord {
    pub item_id: String,
    pub category_id: String,
    pub category_name_ar: String,
    pub group_id: String,
    pub sort_order: u32,
    pub text_ar: String,
    pub count_target: u32,
    pub source_ar: Option<String>,
    pub fadl_ar: Option<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct SearchHitRecord {
    pub kind: String,
    pub id: String,
    pub title: String,
    pub snippet: String,
    pub page: Option<u32>,
    pub surah: Option<u32>,
    pub ayah: Option<u32>,
    pub category_id: Option<String>,
}

/// Strictly synchronous storage port abstracting `content.db` (RO) + `user.db` (RW).
pub trait StoragePort {
    fn get_surah(&self, number: u32) -> CoreResult<Option<SurahRecord>>;
    fn get_ayah(&self, ayah_number: u32) -> CoreResult<Option<AyahRecord>>;
    fn get_mushaf_page(&self, page: u32) -> CoreResult<MushafPageRecord>;
    fn get_ayah_tafsir(&self, surah: u32, ayah: u32) -> CoreResult<AyahTafsirRecord>;
    fn list_athkar_groups(&self) -> CoreResult<Vec<AthkarGroupRecord>>;
    fn list_athkar_by_category(&self, category_key: &str) -> CoreResult<Vec<AthkarItemRecord>>;
    fn search_content_fts(&self, query: &str, limit: usize) -> CoreResult<Vec<SearchHitRecord>>;
    fn search_ayahs(&self, query: &str, limit: usize) -> CoreResult<Vec<AyahSearchHit>>;
    fn search_athkar(&self, query: &str, limit: usize) -> CoreResult<Vec<AthkarSearchHit>>;
    fn search_cities(&self, query: &str, limit: usize) -> CoreResult<Vec<CitySearchHit>>;

    fn save_progress(&self, progress: &UserProgress) -> CoreResult<()>;
    fn get_progress(&self) -> CoreResult<Option<UserProgress>>;
    fn upsert_bookmark(&self, bookmark: &BookmarkRecord) -> CoreResult<()>;
    fn list_bookmarks(&self) -> CoreResult<Vec<BookmarkRecord>>;
    fn upsert_ayah_note(&self, note: &AyahNoteRecord) -> CoreResult<()>;
    fn delete_ayah_note(&self, surah_number: u32, ayah_number: u32) -> CoreResult<bool>;
    fn list_ayah_notes(&self) -> CoreResult<Vec<AyahNoteRecord>>;
    fn upsert_ayah_highlight(&self, highlight: &AyahHighlightRecord) -> CoreResult<()>;
    fn list_ayah_highlights(&self) -> CoreResult<Vec<AyahHighlightRecord>>;
    fn set_preference(&self, key: &str, value_json: &str, updated_at_ms: i64) -> CoreResult<()>;
    fn get_preference(&self, key: &str) -> CoreResult<Option<String>>;
    fn set_setting(&self, key: &str, value_json: &str, updated_at: i64) -> CoreResult<()>;
    fn get_setting(&self, key: &str) -> CoreResult<Option<String>>;
    fn log_salah(&self, entry: &SalahLogEntry) -> CoreResult<()>;
    fn list_salah_log(&self, day_key: &str) -> CoreResult<Vec<SalahLogEntry>>;
    fn upsert_exemption_range(&self, range: &ExemptionRange) -> CoreResult<()>;
    fn list_exemption_ranges(&self) -> CoreResult<Vec<ExemptionRange>>;
}

/// Atomically write `widget_snapshot.json` via sibling temp file + `fsync` + `rename`.
pub fn write_widget_snapshot_json(path: &Path, snapshot: &WidgetSnapshot) -> CoreResult<()> {
    let parent = path.parent().unwrap_or_else(|| Path::new("."));
    if !parent.as_os_str().is_empty() {
        fs::create_dir_all(parent)?;
    }
    let file_name = path
        .file_name()
        .and_then(|n| n.to_str())
        .ok_or_else(|| CoreError::InvalidInput("snapshot path must have a file name".into()))?;
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let tmp_path = parent.join(format!(".{file_name}.{}.{nanos}.tmp", std::process::id()));

    let bytes = serde_json::to_vec_pretty(snapshot)?;
    {
        let mut file = File::create(&tmp_path)?;
        file.write_all(&bytes)?;
        file.sync_all()?;
    }
    fs::rename(&tmp_path, path)?;
    Ok(())
}

/// Read and deserialize `widget_snapshot.json`.
pub fn read_widget_snapshot_json(path: &Path) -> CoreResult<WidgetSnapshot> {
    let bytes = fs::read(path)?;
    Ok(serde_json::from_slice(&bytes)?)
}
