//! UniFFI Error, Prayer, Qibla, and Hijri DTOs (strictly sync, Swift-friendly).

use crate::{
    CalculationMethod, Coordinates, CoreError, DayPrayerTimes, HighLatitudeRule, HijriDate,
    Madhab, PolarCircleResolution, PrayerAdjustments, PrayerConfig, PrayerName, Shafaq,
};

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum CoreFfiError {
    #[error("storage error: {msg}")]
    Storage { msg: String },
    #[error("io error: {msg}")]
    Io { msg: String },
    #[error("json error: {msg}")]
    Json { msg: String },
    #[error("invalid input: {msg}")]
    InvalidInput { msg: String },
    #[error("not found: {msg}")]
    NotFound { msg: String },
    #[error("invalid timezone: {msg}")]
    Timezone { msg: String },
    #[error("unresolved prayer time: {msg}")]
    UnresolvedPrayerTime { msg: String },
    #[error("internal lock poisoned")]
    LockPoisoned,
}

impl From<CoreError> for CoreFfiError {
    fn from(err: CoreError) -> Self {
        match err {
            CoreError::Storage(e) => Self::Storage { msg: e.to_string() },
            CoreError::Io(e) => Self::Io { msg: e.to_string() },
            CoreError::Json(e) => Self::Json { msg: e.to_string() },
            CoreError::InvalidInput(msg) => Self::InvalidInput { msg },
            CoreError::NotFound(msg) => Self::NotFound { msg },
            CoreError::Timezone(msg) => Self::Timezone { msg },
            CoreError::UnresolvedPrayerTime(msg) => Self::UnresolvedPrayerTime { msg },
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum FfiCalculationMethod {
    MuslimWorldLeague,
    Egyptian,
    Karachi,
    UmmAlQura,
    Dubai,
    MoonsightingCommittee,
    NorthAmerica,
    Kuwait,
    Qatar,
    Singapore,
    Tehran,
    Turkey,
}

impl From<FfiCalculationMethod> for CalculationMethod {
    fn from(m: FfiCalculationMethod) -> Self {
        match m {
            FfiCalculationMethod::MuslimWorldLeague => Self::MuslimWorldLeague,
            FfiCalculationMethod::Egyptian => Self::Egyptian,
            FfiCalculationMethod::Karachi => Self::Karachi,
            FfiCalculationMethod::UmmAlQura => Self::UmmAlQura,
            FfiCalculationMethod::Dubai => Self::Dubai,
            FfiCalculationMethod::MoonsightingCommittee => Self::MoonsightingCommittee,
            FfiCalculationMethod::NorthAmerica => Self::NorthAmerica,
            FfiCalculationMethod::Kuwait => Self::Kuwait,
            FfiCalculationMethod::Qatar => Self::Qatar,
            FfiCalculationMethod::Singapore => Self::Singapore,
            FfiCalculationMethod::Tehran => Self::Tehran,
            FfiCalculationMethod::Turkey => Self::Turkey,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum FfiMadhab {
    Shafi,
    Hanafi,
}

impl From<FfiMadhab> for Madhab {
    fn from(m: FfiMadhab) -> Self {
        match m {
            FfiMadhab::Shafi => Self::Shafi,
            FfiMadhab::Hanafi => Self::Hanafi,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum FfiHighLatitudeRule {
    MiddleOfTheNight,
    SeventhOfTheNight,
    TwilightAngle,
}

impl From<FfiHighLatitudeRule> for HighLatitudeRule {
    fn from(r: FfiHighLatitudeRule) -> Self {
        match r {
            FfiHighLatitudeRule::MiddleOfTheNight => Self::MiddleOfTheNight,
            FfiHighLatitudeRule::SeventhOfTheNight => Self::SeventhOfTheNight,
            FfiHighLatitudeRule::TwilightAngle => Self::TwilightAngle,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Enum)]
pub enum FfiPrayerName {
    Fajr,
    Sunrise,
    Dhuhr,
    Asr,
    Maghrib,
    Isha,
}

impl From<FfiPrayerName> for PrayerName {
    fn from(p: FfiPrayerName) -> Self {
        match p {
            FfiPrayerName::Fajr => Self::Fajr,
            FfiPrayerName::Sunrise => Self::Sunrise,
            FfiPrayerName::Dhuhr => Self::Dhuhr,
            FfiPrayerName::Asr => Self::Asr,
            FfiPrayerName::Maghrib => Self::Maghrib,
            FfiPrayerName::Isha => Self::Isha,
        }
    }
}

#[derive(Debug, Clone, PartialEq, uniffi::Record)]
pub struct FfiPrayerConfig {
    pub lat: f64,
    pub lng: f64,
    pub method: FfiCalculationMethod,
    pub madhab: FfiMadhab,
    pub high_latitude_rule: FfiHighLatitudeRule,
    pub fajr_offset_min: i32,
    pub sunrise_offset_min: i32,
    pub dhuhr_offset_min: i32,
    pub asr_offset_min: i32,
    pub maghrib_offset_min: i32,
    pub isha_offset_min: i32,
}

impl From<FfiPrayerConfig> for PrayerConfig {
    fn from(c: FfiPrayerConfig) -> Self {
        Self {
            coords: Coordinates {
                lat: c.lat,
                lng: c.lng,
            },
            method: c.method.into(),
            madhab: c.madhab.into(),
            high_latitude_rule: c.high_latitude_rule.into(),
            polar_circle_resolution: PolarCircleResolution::AqrabBalad,
            shafaq: Shafaq::General,
            adjustments: PrayerAdjustments {
                fajr: c.fajr_offset_min,
                sunrise: c.sunrise_offset_min,
                dhuhr: c.dhuhr_offset_min,
                asr: c.asr_offset_min,
                maghrib: c.maghrib_offset_min,
                isha: c.isha_offset_min,
            },
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Record)]
pub struct FfiDayPrayerTimes {
    pub fajr: i64,
    pub sunrise: i64,
    pub dhuhr: i64,
    pub asr: i64,
    pub maghrib: i64,
    pub isha: i64,
}

impl From<DayPrayerTimes> for FfiDayPrayerTimes {
    fn from(d: DayPrayerTimes) -> Self {
        Self {
            fajr: d.fajr,
            sunrise: d.sunrise,
            dhuhr: d.dhuhr,
            asr: d.asr,
            maghrib: d.maghrib,
            isha: d.isha,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, uniffi::Record)]
pub struct FfiQiblaResult {
    pub bearing_degrees: f64,
    pub distance_km: f64,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct FfiHijriDate {
    pub year: i32,
    pub month: u8,
    pub day: u8,
    pub month_name_ar: String,
}

impl FfiHijriDate {
    pub fn from_hijri_with_name(h: HijriDate, month_name_ar: &str) -> Self {
        Self {
            year: h.year,
            month: h.month,
            day: h.day,
            month_name_ar: month_name_ar.to_string(),
        }
    }
}
