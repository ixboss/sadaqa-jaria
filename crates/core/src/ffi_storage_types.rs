//! UniFFI Search, User Storage, Salah Log, and Widget Snapshot DTOs.

use crate::ffi_types::FfiPrayerName;
use crate::{
    AthkarSearchHit, AyahNoteRecord, AyahSearchHit, BookmarkRecord, CitySearchHit, SalahLogEntry,
    SalahName, SalahStatus, UserProgress, WidgetPrayerItem, WidgetSnapshot,
};

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum FfiSalahName {
    Fajr,
    Dhuhr,
    Asr,
    Maghrib,
    Isha,
}

impl From<FfiSalahName> for SalahName {
    fn from(n: FfiSalahName) -> Self {
        match n {
            FfiSalahName::Fajr => Self::Fajr,
            FfiSalahName::Dhuhr => Self::Dhuhr,
            FfiSalahName::Asr => Self::Asr,
            FfiSalahName::Maghrib => Self::Maghrib,
            FfiSalahName::Isha => Self::Isha,
        }
    }
}

impl From<SalahName> for FfiSalahName {
    fn from(n: SalahName) -> Self {
        match n {
            SalahName::Fajr => Self::Fajr,
            SalahName::Dhuhr => Self::Dhuhr,
            SalahName::Asr => Self::Asr,
            SalahName::Maghrib => Self::Maghrib,
            SalahName::Isha => Self::Isha,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum FfiSalahStatus {
    Prayed,
    Late,
    Missed,
    Exempt,
}

impl From<FfiSalahStatus> for SalahStatus {
    fn from(s: FfiSalahStatus) -> Self {
        match s {
            FfiSalahStatus::Prayed => Self::Prayed,
            FfiSalahStatus::Late => Self::Late,
            FfiSalahStatus::Missed => Self::Missed,
            FfiSalahStatus::Exempt => Self::Exempt,
        }
    }
}

impl From<SalahStatus> for FfiSalahStatus {
    fn from(s: SalahStatus) -> Self {
        match s {
            SalahStatus::Prayed => Self::Prayed,
            SalahStatus::Late => Self::Late,
            SalahStatus::Missed => Self::Missed,
            SalahStatus::Exempt => Self::Exempt,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiAyahSearchHit {
    pub ayah_number: u32,
    pub surah: u32,
    pub number_in_surah: u32,
    pub page: u32,
    pub text_uthmani: String,
}

impl From<AyahSearchHit> for FfiAyahSearchHit {
    fn from(h: AyahSearchHit) -> Self {
        Self {
            ayah_number: h.ayah_number,
            surah: h.surah,
            number_in_surah: h.number_in_surah,
            page: h.page,
            text_uthmani: h.text_uthmani,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiAthkarSearchHit {
    pub item_id: String,
    pub category_id: String,
    pub text_ar: String,
    pub count_target: u32,
}

impl From<AthkarSearchHit> for FfiAthkarSearchHit {
    fn from(h: AthkarSearchHit) -> Self {
        Self {
            item_id: h.item_id,
            category_id: h.category_id,
            text_ar: h.text_ar,
            count_target: h.count_target,
        }
    }
}

#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct FfiCitySearchHit {
    pub city_id: i64,
    pub name_ar: String,
    pub name_en: String,
    pub country_en: String,
    pub lat: f64,
    pub lng: f64,
    pub timezone: String,
}

impl From<CitySearchHit> for FfiCitySearchHit {
    fn from(h: CitySearchHit) -> Self {
        Self {
            city_id: h.city_id,
            name_ar: h.name_ar,
            name_en: h.name_en,
            country_en: h.country_en,
            lat: h.lat,
            lng: h.lng,
            timezone: h.timezone,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiUserProgress {
    pub uuid: String,
    pub page: u32,
    pub line_number: u32,
    pub surah: Option<u32>,
    pub ayah_number: Option<u32>,
    pub updated_at: i64,
}

impl From<UserProgress> for FfiUserProgress {
    fn from(p: UserProgress) -> Self {
        Self {
            uuid: p.uuid,
            page: p.page,
            line_number: p.line_number,
            surah: p.surah,
            ayah_number: p.ayah_number,
            updated_at: p.updated_at,
        }
    }
}

impl From<FfiUserProgress> for UserProgress {
    fn from(p: FfiUserProgress) -> Self {
        Self {
            uuid: p.uuid,
            page: p.page,
            line_number: p.line_number,
            surah: p.surah,
            ayah_number: p.ayah_number,
            updated_at: p.updated_at,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiBookmarkRecord {
    pub uuid: String,
    pub page: u32,
    pub line_number: Option<u32>,
    pub ayah_number: Option<u32>,
    pub label_ar: Option<String>,
    pub created_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

impl From<BookmarkRecord> for FfiBookmarkRecord {
    fn from(b: BookmarkRecord) -> Self {
        Self {
            uuid: b.uuid,
            page: b.page,
            line_number: b.line_number,
            ayah_number: b.ayah_number,
            label_ar: b.label_ar,
            created_at: b.created_at,
            updated_at: b.updated_at,
            deleted: b.deleted,
        }
    }
}

impl From<FfiBookmarkRecord> for BookmarkRecord {
    fn from(b: FfiBookmarkRecord) -> Self {
        Self {
            uuid: b.uuid,
            page: b.page,
            line_number: b.line_number,
            ayah_number: b.ayah_number,
            label_ar: b.label_ar,
            created_at: b.created_at,
            updated_at: b.updated_at,
            deleted: b.deleted,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiAyahNoteRecord {
    pub id: String,
    pub surah_number: u32,
    pub ayah_number: u32,
    pub page_number: u32,
    pub text: String,
    pub created_at_ms: i64,
    pub updated_at_ms: i64,
}

impl From<AyahNoteRecord> for FfiAyahNoteRecord {
    fn from(n: AyahNoteRecord) -> Self {
        Self {
            id: n.id,
            surah_number: n.surah_number,
            ayah_number: n.ayah_number,
            page_number: n.page_number,
            text: n.text,
            created_at_ms: n.created_at_ms,
            updated_at_ms: n.updated_at_ms,
        }
    }
}

impl From<FfiAyahNoteRecord> for AyahNoteRecord {
    fn from(n: FfiAyahNoteRecord) -> Self {
        Self {
            id: n.id,
            surah_number: n.surah_number,
            ayah_number: n.ayah_number,
            page_number: n.page_number,
            text: n.text,
            created_at_ms: n.created_at_ms,
            updated_at_ms: n.updated_at_ms,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiSalahLogEntry {
    pub uuid: String,
    pub day_key: String,
    pub prayer_name: FfiSalahName,
    pub status: FfiSalahStatus,
    pub logged_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

impl From<SalahLogEntry> for FfiSalahLogEntry {
    fn from(e: SalahLogEntry) -> Self {
        Self {
            uuid: e.uuid,
            day_key: e.day_key,
            prayer_name: e.prayer_name.into(),
            status: e.status.into(),
            logged_at: e.logged_at,
            updated_at: e.updated_at,
            deleted: e.deleted,
        }
    }
}

impl From<FfiSalahLogEntry> for SalahLogEntry {
    fn from(e: FfiSalahLogEntry) -> Self {
        Self {
            uuid: e.uuid,
            day_key: e.day_key,
            prayer_name: e.prayer_name.into(),
            status: e.status.into(),
            logged_at: e.logged_at,
            updated_at: e.updated_at,
            deleted: e.deleted,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiWidgetPrayerItem {
    pub name: FfiPrayerName,
    pub at_ms: i64,
    pub formatted: String,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiWidgetSnapshot {
    pub schema_version: u32,
    pub generated_at_ms: i64,
    pub city_name: String,
    pub timezone: String,
    pub hijri_date_label: String,
    pub use_arabic_indic_digits: bool,
    pub next_prayer: FfiPrayerName,
    pub next_prayer_at_ms: i64,
    pub next_prayer_formatted: String,
    pub prayers: Vec<FfiWidgetPrayerItem>,
}

impl From<FfiWidgetSnapshot> for WidgetSnapshot {
    fn from(s: FfiWidgetSnapshot) -> Self {
        Self {
            schema_version: s.schema_version,
            generated_at_ms: s.generated_at_ms,
            city_name: s.city_name,
            timezone: s.timezone,
            hijri_date_label: s.hijri_date_label,
            use_arabic_indic_digits: s.use_arabic_indic_digits,
            next_prayer: s.next_prayer.into(),
            next_prayer_at_ms: s.next_prayer_at_ms,
            next_prayer_formatted: s.next_prayer_formatted,
            prayers: s
                .prayers
                .into_iter()
                .map(|p| WidgetPrayerItem {
                    name: p.name.into(),
                    at_ms: p.at_ms,
                    formatted: p.formatted,
                })
                .collect(),
        }
    }
}
