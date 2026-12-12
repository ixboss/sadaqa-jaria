//! Frozen `widget_snapshot.json` v1 contract and pure deterministic builder.
//!
//! Additive-only v1 JSON DTO with Maghrib-shifted `islamic_day_name` & Hijri
//! rollover, Western (`123`) vs Arabic-Indic (`١٢٣`) 12-hour `h:mm AM/PM`
//! formatting, stable prayer IDs, and zero hidden wall-clock reads.

use crate::alert_planner::stable_prayer_alert_id;
use crate::hijri::{clamp_hijri_offset, month_name_ar, to_hijri_for_instant};
use crate::prayer::{
    PrayerConfig, PrayerName, compute_prayer_times, format_time_12h, next_prayer,
    to_arabic_indic_digits,
};
use crate::{CoreError, CoreResult};
use chrono::{DateTime, Datelike, Weekday};
use chrono_tz::Tz;
use serde::{Deserialize, Serialize};
use std::str::FromStr;

pub const WIDGET_SNAPSHOT_SCHEMA_VERSION: u32 = 1;

const ARABIC_WEEKDAYS: [&str; 7] = [
    "الأحد",
    "الإثنين",
    "الثلاثاء",
    "الأربعاء",
    "الخميس",
    "الجمعة",
    "السبت",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum DigitMode {
    #[default]
    Western,
    ArabicIndic,
}

impl DigitMode {
    pub fn is_arabic_indic(self) -> bool {
        matches!(self, Self::ArabicIndic)
    }
}

fn default_rollover_at_maghrib() -> bool {
    true
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetPreferencesV1 {
    #[serde(default)]
    pub digit_mode: DigitMode,
    #[serde(default)]
    pub hijri_offset: i8,
    #[serde(default = "default_rollover_at_maghrib")]
    pub rollover_at_maghrib: bool,
}

impl Default for WidgetPreferencesV1 {
    fn default() -> Self {
        Self {
            digit_mode: DigitMode::Western,
            hijri_offset: 0,
            rollover_at_maghrib: true,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetReadingProgressV1 {
    pub page: u32,
    pub surah: Option<u32>,
    pub ayah_number: Option<u32>,
    pub updated_at_utc_ms: i64,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct WidgetSnapshotRequestV1 {
    pub now_utc_ms: i64,
    pub tz_id: String,
    pub locale: String,
    pub city_name: String,
    pub prayer_config: PrayerConfig,
    #[serde(default)]
    pub preferences: WidgetPreferencesV1,
    #[serde(default)]
    pub reading_progress: Option<WidgetReadingProgressV1>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetHijriDateV1 {
    pub year: i32,
    pub month: u8,
    pub day: u8,
    pub month_name_ar: String,
    pub islamic_day_name: String,
    pub hijri_offset: i8,
    pub is_post_maghrib: bool,
    pub formatted_label: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetPrayerEntryV1 {
    pub id: String,
    pub name_key: PrayerName,
    pub time_utc_ms: i64,
    pub formatted_12h: String,
    pub is_obligatory: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct WidgetSnapshotV1 {
    pub schema_version: u32,
    pub generated_at_utc_ms: i64,
    pub tz_id: String,
    pub locale: String,
    pub city_name: String,
    pub digit_mode: DigitMode,
    pub hijri_date: WidgetHijriDateV1,
    pub next_prayer: WidgetPrayerEntryV1,
    pub daily_prayers: Vec<WidgetPrayerEntryV1>,
    pub reading_progress: Option<WidgetReadingProgressV1>,
}

/// Arabic weekday name shifted to the next Islamic day at Maghrib.
pub fn islamic_weekday_name_ar(weekday: Weekday, post_maghrib_rollover: bool) -> &'static str {
    let base_idx = match weekday {
        Weekday::Sun => 0,
        Weekday::Mon => 1,
        Weekday::Tue => 2,
        Weekday::Wed => 3,
        Weekday::Thu => 4,
        Weekday::Fri => 5,
        Weekday::Sat => 6,
    };
    let idx = if post_maghrib_rollover {
        (base_idx + 1) % 7
    } else {
        base_idx
    };
    ARABIC_WEEKDAYS[idx]
}

fn day_key_for_instant(epoch_ms: i64, tz: Tz) -> CoreResult<String> {
    let dt = DateTime::from_timestamp_millis(epoch_ms)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid epoch ms: {epoch_ms}")))?
        .with_timezone(&tz);
    let d = dt.date_naive();
    Ok(format!("{:04}-{:02}-{:02}", d.year(), d.month(), d.day()))
}

/// Pure deterministic builder for `widget_snapshot.json` v1.
pub fn build_widget_snapshot_v1(req: &WidgetSnapshotRequestV1) -> CoreResult<WidgetSnapshotV1> {
    if req.locale.trim().is_empty() {
        return Err(CoreError::InvalidInput("locale must not be empty".into()));
    }
    let tz = Tz::from_str(&req.tz_id).map_err(|_| CoreError::Timezone(req.tz_id.clone()))?;
    let now_dt = DateTime::from_timestamp_millis(req.now_utc_ms)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid epoch ms: {}", req.now_utc_ms)))?
        .with_timezone(&tz);
    let today = now_dt.date_naive();
    let today_key = format!("{:04}-{:02}-{:02}", today.year(), today.month(), today.day());

    let today_times = compute_prayer_times(today.year(), today.month(), today.day(), &req.prayer_config)?;
    let use_arabic = req.preferences.digit_mode.is_arabic_indic();
    let clamped_offset = clamp_hijri_offset(req.preferences.hijri_offset);
    let is_post_maghrib = req.now_utc_ms >= today_times.maghrib;
    let should_rollover = req.preferences.rollover_at_maghrib && is_post_maghrib;

    let hijri = to_hijri_for_instant(
        req.now_utc_ms,
        today_times.maghrib,
        &req.tz_id,
        clamped_offset,
        req.preferences.rollover_at_maghrib,
    )?;
    let month_ar = month_name_ar(hijri.month)?.to_string();
    let islamic_day = islamic_weekday_name_ar(today.weekday(), should_rollover).to_string();
    let raw_hijri_label = format!("{} {} {}", hijri.day, month_ar, hijri.year);
    let formatted_hijri_label = if use_arabic {
        to_arabic_indic_digits(&raw_hijri_label)
    } else {
        raw_hijri_label
    };

    let mut daily_prayers = Vec::with_capacity(6);
    for (name, at_ms) in today_times.all() {
        let formatted_12h = format_time_12h(at_ms, &req.tz_id, use_arabic)?;
        daily_prayers.push(WidgetPrayerEntryV1 {
            id: stable_prayer_alert_id(&today_key, name, 0),
            name_key: name,
            time_utc_ms: at_ms,
            formatted_12h,
            is_obligatory: name != PrayerName::Sunrise,
        });
    }

    let next_info = next_prayer(req.now_utc_ms, &req.tz_id, &req.prayer_config)?;
    let next_day_key = day_key_for_instant(next_info.next_at_ms, tz)?;
    let next_formatted = format_time_12h(next_info.next_at_ms, &req.tz_id, use_arabic)?;
    let next_prayer_entry = WidgetPrayerEntryV1 {
        id: stable_prayer_alert_id(&next_day_key, next_info.next_name, 0),
        name_key: next_info.next_name,
        time_utc_ms: next_info.next_at_ms,
        formatted_12h: next_formatted,
        is_obligatory: next_info.next_name != PrayerName::Sunrise,
    };

    Ok(WidgetSnapshotV1 {
        schema_version: WIDGET_SNAPSHOT_SCHEMA_VERSION,
        generated_at_utc_ms: req.now_utc_ms,
        tz_id: req.tz_id.clone(),
        locale: req.locale.clone(),
        city_name: req.city_name.clone(),
        digit_mode: req.preferences.digit_mode,
        hijri_date: WidgetHijriDateV1 {
            year: hijri.year,
            month: hijri.month,
            day: hijri.day,
            month_name_ar: month_ar,
            islamic_day_name: islamic_day,
            hijri_offset: clamped_offset,
            is_post_maghrib,
            formatted_label: formatted_hijri_label,
        },
        next_prayer: next_prayer_entry,
        daily_prayers,
        reading_progress: req.reading_progress.clone(),
    })
}

/// Build and serialize `widget_snapshot.json` v1 to canonical pretty JSON.
pub fn build_widget_snapshot_v1_json(req: &WidgetSnapshotRequestV1) -> CoreResult<String> {
    let snapshot = build_widget_snapshot_v1(req)?;
    Ok(serde_json::to_string_pretty(&snapshot)?)
}
