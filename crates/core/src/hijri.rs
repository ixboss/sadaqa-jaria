//! Offline Umm al-Qura (1400-1500 AH) + tabular fallback Hijri calendar engine.
//!
//! Supports `±2` day user offset clamping and optional Maghrib rollover.

use crate::{CoreError, CoreResult};
use chrono::{DateTime, Datelike, Duration, NaiveDate};
use chrono_tz::Tz;
use serde::{Deserialize, Serialize};
use std::str::FromStr;

pub const HIJRI_OFFSET_MIN: i8 = -2;
pub const HIJRI_OFFSET_MAX: i8 = 2;

const UQ_START_YEAR: i32 = 1400;
const UQ_END_YEAR: i32 = 1500;
/// Julian Day Number of 1400-01-01 AH (1979-11-21 Gregorian, Umm al-Qura).
const UQ_START_JDN: i64 = 2_444_199;

/// Bitmask of 30-day months for Umm al-Qura years 1400..=1500 AH (bit 0 = Muharram).
/// Extracted directly from ICU `islamic-umalqura` for 100% parity with `hijri.js`.
const UQ_MONTH_MASKS: [u16; 101] = [
    0xaa5, 0xa4b, 0x497, 0x937, 0x2b6, 0x975, 0xd69, 0xd52, 0xc95, 0x92b,
    0x25b, 0x4db, 0x9d5, 0x5d2, 0xda5, 0xd4a, 0xa95, 0x54d, 0xaad, 0x3aa,
    0xbd2, 0xbc4, 0xb89, 0xa95, 0x52d, 0x5ad, 0xb6a, 0x6d4, 0xdc9, 0xd92,
    0xaa6, 0x956, 0x2ae, 0x56d, 0x36a, 0xb55, 0xaaa, 0x94d, 0x49d, 0x95d,
    0x2ba, 0x5b5, 0x5aa, 0xd55, 0xa9a, 0x92e, 0x26e, 0x55d, 0xada, 0x6d4,
    0x6a5, 0xb27, 0xa4d, 0x4ad, 0x56d, 0xb5a, 0x754, 0xf49, 0xe92, 0xd26,
    0xa56, 0x356, 0x6b5, 0xbaa, 0xb92, 0xb25, 0x68b, 0xa9b, 0x55a, 0xada,
    0x5b4, 0xda9, 0xb52, 0xa9a, 0x536, 0x276, 0x575, 0xaf2, 0x6d4, 0x6a9,
    0x555, 0x2ad, 0x4bd, 0x9ba, 0x574, 0xb69, 0xb52, 0xa95, 0x52d, 0xa5d,
    0x4da, 0xad9, 0x6b2, 0xe95, 0xe2a, 0xc96, 0x92e, 0xaad, 0x56a, 0xd65,
    0xd4a,
];

const HIJRI_MONTHS_AR: [&str; 12] = [
    "محرم",
    "صفر",
    "ربيع الأول",
    "ربيع الثاني",
    "جمادى الأولى",
    "جمادى الآخرة",
    "رجب",
    "شعبان",
    "رمضان",
    "شوال",
    "ذو القعدة",
    "ذو الحجة",
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct HijriDate {
    pub year: i32,
    pub month: u8,
    pub day: u8,
}

/// Clamp user Hijri day offset strictly into `[-2, +2]`.
#[inline]
pub fn clamp_hijri_offset(offset_days: i8) -> i8 {
    offset_days.clamp(HIJRI_OFFSET_MIN, HIJRI_OFFSET_MAX)
}

/// Arabic month name for Hijri month `1..=12`.
pub fn month_name_ar(month: u8) -> CoreResult<&'static str> {
    if !(1..=12).contains(&month) {
        return Err(CoreError::InvalidInput(format!(
            "hijri month must be 1..=12, got {month}"
        )));
    }
    Ok(HIJRI_MONTHS_AR[(month - 1) as usize])
}

#[inline]
fn gregorian_to_jdn(year: i32, month: u8, day: u8) -> i64 {
    let y = i64::from(year);
    let m = i64::from(month);
    let d = i64::from(day);
    let a = (14 - m) / 12;
    let yy = y + 4800 - a;
    let mm = m + 12 * a - 3;
    d + (153 * mm + 2) / 5 + 365 * yy + yy / 4 - yy / 100 + yy / 400 - 32045
}

fn jdn_to_gregorian(jdn: i64) -> (i32, u8, u8) {
    let a = jdn + 32044;
    let b = (4 * a + 3) / 146097;
    let c = a - (146097 * b) / 4;
    let d = (4 * c + 3) / 1461;
    let e = c - (1461 * d) / 4;
    let m = (5 * e + 2) / 153;
    let day = (e - (153 * m + 2) / 5 + 1) as u8;
    let month = (m + 3 - 12 * (m / 10)) as u8;
    let year = (100 * b + d - 4800 + m / 10) as i32;
    (year, month, day)
}

#[inline]
fn uq_month_len(year_idx: usize, month0: u8) -> i64 {
    if (UQ_MONTH_MASKS[year_idx] & (1 << month0)) != 0 {
        30
    } else {
        29
    }
}

#[inline]
fn uq_year_len(year_idx: usize) -> i64 {
    348 + i64::from(UQ_MONTH_MASKS[year_idx].count_ones())
}

fn uq_end_jdn_exclusive() -> i64 {
    let total: i64 = (0..UQ_MONTH_MASKS.len()).map(uq_year_len).sum();
    UQ_START_JDN + total
}

fn tabular_jdn_to_hijri(jdn: i64) -> HijriDate {
    let l = jdn - 1_948_440 + 10632;
    let n = (l - 1) / 10631;
    let l = l - 10631 * n + 354;
    let j = ((10985 - l) / 5316) * ((50 * l) / 17719) + (l / 5670) * ((43 * l) / 15238);
    let l = l - ((30 - j) / 15) * ((17719 * j) / 50) - (j / 16) * ((15238 * j) / 43) + 29;
    let month = ((24 * l) / 709) as u8;
    let day = (l - (709 * i64::from(month)) / 24) as u8;
    let year = (30 * n + j - 30) as i32;
    HijriDate { year, month, day }
}

fn tabular_hijri_to_jdn(h: HijriDate) -> i64 {
    let y = i64::from(h.year);
    let m = i64::from(h.month);
    let d = i64::from(h.day);
    (11 * y + 3) / 30 + 354 * y + 30 * m - (m - 1) / 2 + d + 1_948_440 - 385
}

fn jdn_to_hijri(jdn: i64) -> HijriDate {
    if jdn >= UQ_START_JDN && jdn < uq_end_jdn_exclusive() {
        let mut cursor = UQ_START_JDN;
        for (idx, _) in UQ_MONTH_MASKS.iter().enumerate() {
            let y_len = uq_year_len(idx);
            if jdn < cursor + y_len {
                let mut m_cursor = cursor;
                for m0 in 0..12_u8 {
                    let m_len = uq_month_len(idx, m0);
                    if jdn < m_cursor + m_len {
                        return HijriDate {
                            year: UQ_START_YEAR + idx as i32,
                            month: m0 + 1,
                            day: (jdn - m_cursor + 1) as u8,
                        };
                    }
                    m_cursor += m_len;
                }
            }
            cursor += y_len;
        }
    }
    tabular_jdn_to_hijri(jdn)
}

/// Convert a Gregorian date `(year, month, day)` to Hijri (Umm al-Qura 1400-1500 AH, tabular fallback).
pub fn to_hijri(year: i32, month: u8, day: u8) -> CoreResult<HijriDate> {
    if NaiveDate::from_ymd_opt(year, u32::from(month), u32::from(day)).is_none() {
        return Err(CoreError::InvalidInput(format!(
            "invalid gregorian date: {year}-{month:02}-{day:02}"
        )));
    }
    Ok(jdn_to_hijri(gregorian_to_jdn(year, month, day)))
}

/// Convert a Hijri date to Gregorian `(year, month, day)`.
pub fn from_hijri(hijri: HijriDate) -> CoreResult<(i32, u8, u8)> {
    if !(1..=12).contains(&hijri.month) || !(1..=30).contains(&hijri.day) {
        return Err(CoreError::InvalidInput(format!(
            "invalid hijri date: {}-{:02}-{:02}",
            hijri.year, hijri.month, hijri.day
        )));
    }
    if (UQ_START_YEAR..=UQ_END_YEAR).contains(&hijri.year) {
        let target_idx = (hijri.year - UQ_START_YEAR) as usize;
        let max_day = uq_month_len(target_idx, hijri.month - 1) as u8;
        if hijri.day > max_day {
            return Err(CoreError::InvalidInput(format!(
                "hijri date does not exist: {}-{:02}-{:02}",
                hijri.year, hijri.month, hijri.day
            )));
        }
        let mut jdn = UQ_START_JDN;
        for idx in 0..target_idx {
            jdn += uq_year_len(idx);
        }
        for m0 in 0..(hijri.month - 1) {
            jdn += uq_month_len(target_idx, m0);
        }
        jdn += i64::from(hijri.day - 1);
        return Ok(jdn_to_gregorian(jdn));
    }
    Ok(jdn_to_gregorian(tabular_hijri_to_jdn(hijri)))
}

/// Convert a Gregorian date to Hijri with a user day offset clamped to `[-2, +2]`.
pub fn to_hijri_with_offset(
    year: i32,
    month: u8,
    day: u8,
    offset_days: i8,
) -> CoreResult<HijriDate> {
    let base = NaiveDate::from_ymd_opt(year, u32::from(month), u32::from(day)).ok_or_else(|| {
        CoreError::InvalidInput(format!(
            "invalid gregorian date: {year}-{month:02}-{day:02}"
        ))
    })?;
    let shifted = base + Duration::days(i64::from(clamp_hijri_offset(offset_days)));
    to_hijri(shifted.year(), shifted.month() as u8, shifted.day() as u8)
}

/// Compute the Hijri date for an epoch-ms instant in `tz_name`, supporting
/// Maghrib rollover (Islamic day starts at sunset) and `±2` day offset.
pub fn to_hijri_for_instant(
    now_epoch_ms: i64,
    maghrib_epoch_ms: i64,
    tz_name: &str,
    offset_days: i8,
    rollover_at_maghrib: bool,
) -> CoreResult<HijriDate> {
    let tz = Tz::from_str(tz_name).map_err(|_| CoreError::Timezone(tz_name.to_string()))?;
    let dt = DateTime::from_timestamp_millis(now_epoch_ms)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid epoch ms: {now_epoch_ms}")))?
        .with_timezone(&tz);
    let mut civil = dt.date_naive();
    if rollover_at_maghrib && now_epoch_ms >= maghrib_epoch_ms {
        civil += Duration::days(1);
    }
    to_hijri_with_offset(
        civil.year(),
        civil.month() as u8,
        civil.day() as u8,
        offset_days,
    )
}
