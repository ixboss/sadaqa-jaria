//! DTOs, constants, and priority definitions for the `<=58`-slot alert planner.

use crate::prayer::{PrayerConfig, PrayerName};
use crate::widget_snapshot::DigitMode;
use serde::{Deserialize, Serialize};

pub const ALERT_PLAN_SCHEMA_VERSION: u32 = 1;
pub const MAX_ALERT_SLOTS: usize = 58;
pub const DEFAULT_HORIZON_DAYS: u16 = 15;
pub const MAX_HORIZON_DAYS: u16 = 30;
pub const PRAYER_ID_PREFIX: &str = "athar.prayer.";
pub const REMINDER_ID_PREFIX: &str = "athar.reminder.";

pub(crate) const OBLIGATORY_PRAYERS: [PrayerName; 5] = [
    PrayerName::Fajr,
    PrayerName::Dhuhr,
    PrayerName::Asr,
    PrayerName::Maghrib,
    PrayerName::Isha,
];

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum AlertKindV1 {
    Adhan,
    PreAdhan,
    FridayAlKahf,
    SunnahMonThu,
    WhiteDays,
    AthkarMorning,
    AthkarEvening,
}

impl AlertKindV1 {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Adhan => "adhan",
            Self::PreAdhan => "pre_adhan",
            Self::FridayAlKahf => "friday_alkahf",
            Self::SunnahMonThu => "sunnah_mon_thu",
            Self::WhiteDays => "white_days",
            Self::AthkarMorning => "athkar_morning",
            Self::AthkarEvening => "athkar_evening",
        }
    }

    /// Lower number = higher priority. Obligatory Adhan (1) is never evicted by lower tiers.
    pub fn priority(self) -> u8 {
        match self {
            Self::Adhan => 1,
            Self::PreAdhan => 2,
            Self::FridayAlKahf => 3,
            Self::SunnahMonThu | Self::WhiteDays => 4,
            Self::AthkarMorning | Self::AthkarEvening => 5,
        }
    }
}

fn default_enabled_prayers() -> Vec<PrayerName> {
    OBLIGATORY_PRAYERS.to_vec()
}
fn default_sound_clip() -> String {
    "makkah_adhan.caf".to_string()
}
fn default_horizon_days() -> u16 {
    DEFAULT_HORIZON_DAYS
}
fn default_max_slots() -> u16 {
    MAX_ALERT_SLOTS as u16
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AlertPreferencesV1 {
    #[serde(default = "default_enabled_prayers")]
    pub enabled_prayers: Vec<PrayerName>,
    #[serde(default)]
    pub pre_adhan_minutes: u16,
    #[serde(default)]
    pub digit_mode: DigitMode,
    #[serde(default)]
    pub hijri_offset: i8,
    #[serde(default)]
    pub friday_alkahf_enabled: bool,
    #[serde(default)]
    pub sunnah_mon_thu_enabled: bool,
    #[serde(default)]
    pub white_days_enabled: bool,
    #[serde(default)]
    pub athkar_enabled: bool,
    #[serde(default = "default_sound_clip")]
    pub sound_clip: String,
    #[serde(default)]
    pub fajr_alarm_kit_opt_in: bool,
}

impl Default for AlertPreferencesV1 {
    fn default() -> Self {
        Self {
            enabled_prayers: default_enabled_prayers(),
            pre_adhan_minutes: 0,
            digit_mode: DigitMode::Western,
            hijri_offset: 0,
            friday_alkahf_enabled: false,
            sunnah_mon_thu_enabled: false,
            white_days_enabled: false,
            athkar_enabled: false,
            sound_clip: default_sound_clip(),
            fajr_alarm_kit_opt_in: false,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AlertPlanRequestV1 {
    pub now_utc_ms: i64,
    pub tz_id: String,
    pub locale: String,
    pub prayer_config: PrayerConfig,
    #[serde(default = "default_horizon_days")]
    pub horizon_days: u16,
    #[serde(default = "default_max_slots")]
    pub max_slots: u16,
    #[serde(default)]
    pub preferences: AlertPreferencesV1,
    #[serde(default)]
    pub existing_pending_ids: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct PlannedAlertSlotV1 {
    pub id: String,
    pub day_key: String,
    pub kind: AlertKindV1,
    pub priority: u8,
    pub prayer: Option<PrayerName>,
    pub pre_adhan_minutes: Option<u16>,
    pub trigger_utc_ms: i64,
    pub formatted_12h: String,
    pub title: String,
    pub body: String,
    pub sound_file_name: Option<String>,
    pub is_time_sensitive: bool,
    pub is_fajr_alarm_kit_candidate: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AlertPlanV1 {
    pub schema_version: u32,
    pub generated_at_utc_ms: i64,
    pub tz_id: String,
    pub max_slots: u16,
    pub total_candidates: u32,
    pub horizon_days_covered: u16,
    pub slots: Vec<PlannedAlertSlotV1>,
    pub ids_to_remove: Vec<String>,
}
