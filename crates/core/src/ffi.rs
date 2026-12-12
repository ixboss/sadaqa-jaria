//! Strictly synchronous (`throws`) UniFFI surface for Sadaqa Jaria.
//!
//! ZERO `async` functions or traits: avoids Swift 6 Sendable/continuation traps.

use crate::alert_planner::{AlertPlanRequestV1, plan_alerts_v1_json};
use crate::audio_catalog::{list_reciters_v1, resolve_ayah_audio_path_v1};
use crate::backup::{export_sadaqa_backup_v1, restore_sadaqa_backup_v1};
use crate::hijri::{month_name_ar, to_hijri_with_offset};
use crate::prayer::{Coordinates, compute_prayer_times, distance_to_kaaba_km, qibla_bearing};
use crate::storage::{SqliteStorage, StoragePort, write_widget_snapshot_json};
use crate::widget_snapshot::{
    WidgetReadingProgressV1, WidgetSnapshotRequestV1, build_widget_snapshot_v1_json,
};
use std::path::Path;
use std::sync::{Mutex, MutexGuard};

pub use crate::audio_catalog::AudioReciterV1;
pub use crate::storage::{
    AthkarGroupRecord, AthkarItemRecord, AyahTafsirRecord, MushafAyahRecord, MushafLineRecord,
    MushafPageRecord, SearchHitRecord,
};

pub use crate::ffi_storage_types::{
    FfiAthkarSearchHit, FfiAyahNoteRecord, FfiAyahSearchHit, FfiBookmarkRecord, FfiCitySearchHit,
    FfiSalahLogEntry, FfiSalahName, FfiSalahStatus, FfiUserProgress, FfiWidgetPrayerItem,
    FfiWidgetSnapshot,
};
pub use crate::ffi_types::{
    CoreFfiError, FfiCalculationMethod, FfiDayPrayerTimes, FfiHighLatitudeRule, FfiHijriDate,
    FfiMadhab, FfiPrayerConfig, FfiPrayerName, FfiQiblaResult,
};

#[derive(uniffi::Object)]
pub struct SadaqaCore {
    storage: Mutex<SqliteStorage>,
}

impl SadaqaCore {
    fn lock_storage(&self) -> Result<MutexGuard<'_, SqliteStorage>, CoreFfiError> {
        self.storage.lock().map_err(|_| CoreFfiError::LockPoisoned)
    }
}

#[uniffi::export]
impl SadaqaCore {
    #[uniffi::constructor]
    pub fn open(content_db_path: String, user_db_path: String) -> Result<Self, CoreFfiError> {
        let storage = SqliteStorage::open(Path::new(&content_db_path), Path::new(&user_db_path))?;
        Ok(Self {
            storage: Mutex::new(storage),
        })
    }

    pub fn compute_prayer_times(
        &self,
        year: i32,
        month: u32,
        day: u32,
        config: FfiPrayerConfig,
    ) -> Result<FfiDayPrayerTimes, CoreFfiError> {
        let times = compute_prayer_times(year, month, day, &config.into())?;
        Ok(times.into())
    }

    pub fn compute_qibla(&self, lat: f64, lng: f64) -> Result<FfiQiblaResult, CoreFfiError> {
        let coords = Coordinates { lat, lng };
        let bearing_degrees = qibla_bearing(coords)?;
        let distance_km = distance_to_kaaba_km(coords)?;
        Ok(FfiQiblaResult {
            bearing_degrees,
            distance_km,
        })
    }

    pub fn convert_to_hijri(
        &self,
        year: i32,
        month: u8,
        day: u8,
        offset_days: i8,
    ) -> Result<FfiHijriDate, CoreFfiError> {
        let h = to_hijri_with_offset(year, month, day, offset_days)?;
        let name = month_name_ar(h.month)?;
        Ok(FfiHijriDate::from_hijri_with_name(h, name))
    }

    pub fn get_mushaf_page(&self, page: u32) -> Result<MushafPageRecord, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.get_mushaf_page(page)?)
    }

    pub fn get_ayah_tafsir(
        &self,
        surah: u32,
        ayah: u32,
    ) -> Result<AyahTafsirRecord, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.get_ayah_tafsir(surah, ayah)?)
    }

    pub fn list_athkar_groups(&self) -> Result<Vec<AthkarGroupRecord>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.list_athkar_groups()?)
    }

    pub fn list_athkar_by_category(
        &self,
        category_key: String,
    ) -> Result<Vec<AthkarItemRecord>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.list_athkar_by_category(&category_key)?)
    }

    pub fn search_content_fts(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<SearchHitRecord>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.search_content_fts(&query, limit as usize)?)
    }

    pub fn search_ayahs(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<FfiAyahSearchHit>, CoreFfiError> {
        let guard = self.lock_storage()?;
        let hits = guard.search_ayahs(&query, limit as usize)?;
        Ok(hits.into_iter().map(Into::into).collect())
    }

    pub fn search_athkar(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<FfiAthkarSearchHit>, CoreFfiError> {
        let guard = self.lock_storage()?;
        let hits = guard.search_athkar(&query, limit as usize)?;
        Ok(hits.into_iter().map(Into::into).collect())
    }

    pub fn search_cities(
        &self,
        query: String,
        limit: u32,
    ) -> Result<Vec<FfiCitySearchHit>, CoreFfiError> {
        let guard = self.lock_storage()?;
        let hits = guard.search_cities(&query, limit as usize)?;
        Ok(hits.into_iter().map(Into::into).collect())
    }

    pub fn get_reading_progress(&self) -> Result<Option<FfiUserProgress>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.get_progress()?.map(Into::into))
    }

    pub fn save_reading_progress(&self, progress: FfiUserProgress) -> Result<(), CoreFfiError> {
        let guard = self.lock_storage()?;
        guard.save_progress(&progress.into())?;
        Ok(())
    }

    pub fn upsert_bookmark(&self, bookmark: FfiBookmarkRecord) -> Result<(), CoreFfiError> {
        let guard = self.lock_storage()?;
        guard.upsert_bookmark(&bookmark.into())?;
        Ok(())
    }

    pub fn list_bookmarks(&self) -> Result<Vec<FfiBookmarkRecord>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard
            .list_bookmarks()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn log_salah_state(&self, entry: FfiSalahLogEntry) -> Result<(), CoreFfiError> {
        let guard = self.lock_storage()?;
        guard.log_salah(&entry.into())?;
        Ok(())
    }

    pub fn get_salah_log_for_day(
        &self,
        day_key: String,
    ) -> Result<Vec<FfiSalahLogEntry>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard
            .list_salah_log(&day_key)?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn write_widget_snapshot_atomic(
        &self,
        path: String,
        snapshot: FfiWidgetSnapshot,
    ) -> Result<(), CoreFfiError> {
        write_widget_snapshot_json(Path::new(&path), &snapshot.into())?;
        Ok(())
    }

    pub fn upsert_ayah_note(&self, note: FfiAyahNoteRecord) -> Result<(), CoreFfiError> {
        let guard = self.lock_storage()?;
        guard.upsert_ayah_note(&note.into())?;
        Ok(())
    }

    pub fn delete_ayah_note(
        &self,
        surah_number: u32,
        ayah_number: u32,
    ) -> Result<bool, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard.delete_ayah_note(surah_number, ayah_number)?)
    }

    pub fn list_ayah_notes(&self) -> Result<Vec<FfiAyahNoteRecord>, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(guard
            .list_ayah_notes()?
            .into_iter()
            .map(Into::into)
            .collect())
    }

    pub fn export_sadaqa_backup_v1(&self) -> Result<String, CoreFfiError> {
        let guard = self.lock_storage()?;
        Ok(export_sadaqa_backup_v1(&guard)?)
    }

    pub fn restore_sadaqa_backup_v1(&self, backup_json: String) -> Result<(), CoreFfiError> {
        let mut guard = self.lock_storage()?;
        restore_sadaqa_backup_v1(&mut guard, &backup_json)?;
        Ok(())
    }

    pub fn build_widget_snapshot_v1(&self, request_json: String) -> Result<String, CoreFfiError> {
        let mut req: WidgetSnapshotRequestV1 =
            serde_json::from_str(&request_json).map_err(crate::CoreError::from)?;
        if req.reading_progress.is_none() {
            let guard = self.lock_storage()?;
            if let Some(p) = guard.get_progress()? {
                req.reading_progress = Some(WidgetReadingProgressV1 {
                    page: p.page,
                    surah: p.surah,
                    ayah_number: p.ayah_number,
                    updated_at_utc_ms: p.updated_at,
                });
            }
        }
        Ok(build_widget_snapshot_v1_json(&req)?)
    }

    pub fn plan_alerts_v1(&self, request_json: String) -> Result<String, CoreFfiError> {
        let req: AlertPlanRequestV1 =
            serde_json::from_str(&request_json).map_err(crate::CoreError::from)?;
        Ok(plan_alerts_v1_json(&req)?)
    }

    pub fn list_reciters_v1(&self) -> Result<Vec<AudioReciterV1>, CoreFfiError> {
        Ok(list_reciters_v1())
    }

    pub fn resolve_ayah_audio_path_v1(
        &self,
        reciter_id: String,
        surah: u32,
        ayah: u32,
    ) -> Result<String, CoreFfiError> {
        Ok(resolve_ayah_audio_path_v1(&reciter_id, surah, ayah)?)
    }
}
