//! Deterministic stable-hash alert IDs and `<=58`-slot nearest-first priority
//! budget planner for iOS & Android notification scheduling.
//!
//! Zero wall-clock reads, zero `.unwrap()`, strictly synchronous.

use crate::alert_planner_types::OBLIGATORY_PRAYERS;
use crate::hijri::{clamp_hijri_offset, month_name_ar, to_hijri_with_offset};
use crate::prayer::{
    DayPrayerTimes, PrayerName, compute_prayer_times, format_time_12h, to_arabic_indic_digits,
};
use crate::sha256::sha256_hex;
use crate::widget_snapshot::DigitMode;
use crate::{CoreError, CoreResult};
use chrono::{DateTime, Datelike, Duration, LocalResult, NaiveDate, TimeZone, Weekday};
use chrono_tz::Tz;
use std::collections::{BTreeSet, HashSet};
use std::str::FromStr;

pub use crate::alert_planner_types::{
    ALERT_PLAN_SCHEMA_VERSION, AlertKindV1, AlertPlanRequestV1, AlertPlanV1, AlertPreferencesV1,
    DEFAULT_HORIZON_DAYS, MAX_ALERT_SLOTS, MAX_HORIZON_DAYS, PRAYER_ID_PREFIX,
    PlannedAlertSlotV1, REMINDER_ID_PREFIX,
};

pub fn prayer_name_key(prayer: PrayerName) -> &'static str {
    match prayer {
        PrayerName::Fajr => "fajr",
        PrayerName::Sunrise => "sunrise",
        PrayerName::Dhuhr => "dhuhr",
        PrayerName::Asr => "asr",
        PrayerName::Maghrib => "maghrib",
        PrayerName::Isha => "isha",
    }
}

fn prayer_labels(prayer: PrayerName) -> (&'static str, &'static str) {
    match prayer {
        PrayerName::Fajr => ("Fajr", "الفجر"),
        PrayerName::Sunrise => ("Sunrise", "الشروق"),
        PrayerName::Dhuhr => ("Dhuhr", "الظهر"),
        PrayerName::Asr => ("Asr", "العصر"),
        PrayerName::Maghrib => ("Maghrib", "المغرب"),
        PrayerName::Isha => ("Isha", "العشاء"),
    }
}

pub fn is_managed_alert_id(id: &str) -> bool {
    id.starts_with(PRAYER_ID_PREFIX) || id.starts_with(REMINDER_ID_PREFIX)
}

/// Deterministic cross-platform SHA-256 alert ID (`athar.prayer.<16-hex>`).
pub fn stable_prayer_alert_id(day_key: &str, prayer: PrayerName, pre_adhan_minutes: u16) -> String {
    let kind_tag = if pre_adhan_minutes == 0 {
        "adhan".to_string()
    } else {
        format!("pre_{pre_adhan_minutes}")
    };
    let preimage = format!("athar.v1|prayer|{day_key}|{}|{kind_tag}", prayer_name_key(prayer));
    format!("{PRAYER_ID_PREFIX}{}", &sha256_hex(preimage.as_bytes())[..16])
}

/// Deterministic cross-platform SHA-256 reminder ID (`athar.reminder.<16-hex>`).
pub fn stable_reminder_alert_id(day_key: &str, kind: AlertKindV1) -> String {
    let preimage = format!("athar.v1|reminder|{day_key}|{}", kind.as_str());
    format!("{REMINDER_ID_PREFIX}{}", &sha256_hex(preimage.as_bytes())[..16])
}

fn format_digits(input: &str, mode: DigitMode) -> String {
    if mode.is_arabic_indic() {
        to_arabic_indic_digits(input)
    } else {
        input.to_string()
    }
}

fn local_time_utc_ms(tz: Tz, date: NaiveDate, hour: u32, minute: u32) -> Option<i64> {
    let naive = date.and_hms_opt(hour, minute, 0)?;
    match tz.from_local_datetime(&naive) {
        LocalResult::Single(dt) => Some(dt.timestamp_millis()),
        LocalResult::Ambiguous(early, _) => Some(early.timestamp_millis()),
        LocalResult::None => None,
    }
}

fn prayer_timestamp(times: &DayPrayerTimes, prayer: PrayerName) -> i64 {
    match prayer {
        PrayerName::Fajr => times.fajr,
        PrayerName::Sunrise => times.sunrise,
        PrayerName::Dhuhr => times.dhuhr,
        PrayerName::Asr => times.asr,
        PrayerName::Maghrib => times.maghrib,
        PrayerName::Isha => times.isha,
    }
}

struct CandidateCollector<'a> {
    req: &'a AlertPlanRequestV1,
    slots: Vec<PlannedAlertSlotV1>,
    seen_ids: HashSet<String>,
}

impl<'a> CandidateCollector<'a> {
    fn new(req: &'a AlertPlanRequestV1) -> Self {
        Self {
            req,
            slots: Vec::new(),
            seen_ids: HashSet::new(),
        }
    }

    fn push(&mut self, slot: PlannedAlertSlotV1) {
        if self.seen_ids.insert(slot.id.clone()) {
            self.slots.push(slot);
        }
    }

    fn push_reminder(
        &mut self,
        day_key: &str,
        kind: AlertKindV1,
        trigger_utc_ms: i64,
        title: String,
        body: String,
    ) -> CoreResult<()> {
        if trigger_utc_ms <= self.req.now_utc_ms {
            return Ok(());
        }
        let use_arabic = self.req.preferences.digit_mode.is_arabic_indic();
        let formatted_12h = format_time_12h(trigger_utc_ms, &self.req.tz_id, use_arabic)?;
        self.push(PlannedAlertSlotV1 {
            id: stable_reminder_alert_id(day_key, kind),
            day_key: day_key.to_string(),
            kind,
            priority: kind.priority(),
            prayer: None,
            pre_adhan_minutes: None,
            trigger_utc_ms,
            formatted_12h,
            title,
            body,
            sound_file_name: None,
            is_time_sensitive: false,
            is_fajr_alarm_kit_candidate: false,
        });
        Ok(())
    }
}

fn collect_day_candidates(
    collector: &mut CandidateCollector<'_>,
    tz: Tz,
    date: NaiveDate,
    pre_min: u16,
    hijri_offset: i8,
) -> CoreResult<()> {
    let req = collector.req;
    let prefs = &req.preferences;
    let use_arabic = prefs.digit_mode.is_arabic_indic();
    let day_key = format!("{:04}-{:02}-{:02}", date.year(), date.month(), date.day());
    let times = compute_prayer_times(date.year(), date.month(), date.day(), &req.prayer_config)?;

    for prayer in OBLIGATORY_PRAYERS {
        if !prefs.enabled_prayers.contains(&prayer) {
            continue;
        }
        let prayer_ms = prayer_timestamp(&times, prayer);
        let formatted_prayer = format_time_12h(prayer_ms, &req.tz_id, use_arabic)?;
        let (label_en, label_ar) = prayer_labels(prayer);

        if pre_min > 0 {
            let pre_ms = prayer_ms - i64::from(pre_min) * 60_000;
            if pre_ms > req.now_utc_ms {
                let offset_str = format_digits(&pre_min.to_string(), prefs.digit_mode);
                collector.push(PlannedAlertSlotV1 {
                    id: stable_prayer_alert_id(&day_key, prayer, pre_min),
                    day_key: day_key.clone(),
                    kind: AlertKindV1::PreAdhan,
                    priority: AlertKindV1::PreAdhan.priority(),
                    prayer: Some(prayer),
                    pre_adhan_minutes: Some(pre_min),
                    trigger_utc_ms: pre_ms,
                    formatted_12h: format_time_12h(pre_ms, &req.tz_id, use_arabic)?,
                    title: format!("{label_en} in {offset_str} min • {label_ar}"),
                    body: format!("{label_en} begins at {formatted_prayer}"),
                    sound_file_name: None,
                    is_time_sensitive: true,
                    is_fajr_alarm_kit_candidate: false,
                });
            }
        }

        if prayer_ms > req.now_utc_ms {
            let sound = (!prefs.sound_clip.trim().is_empty()).then(|| prefs.sound_clip.clone());
            collector.push(PlannedAlertSlotV1 {
                id: stable_prayer_alert_id(&day_key, prayer, 0),
                day_key: day_key.clone(),
                kind: AlertKindV1::Adhan,
                priority: AlertKindV1::Adhan.priority(),
                prayer: Some(prayer),
                pre_adhan_minutes: None,
                trigger_utc_ms: prayer_ms,
                formatted_12h: formatted_prayer.clone(),
                title: format!("{label_en} • {label_ar}"),
                body: format!("Time for {label_en} ({formatted_prayer})"),
                sound_file_name: sound,
                is_time_sensitive: true,
                is_fajr_alarm_kit_candidate: prayer == PrayerName::Fajr && prefs.fajr_alarm_kit_opt_in,
            });
        }
    }

    if prefs.friday_alkahf_enabled && date.weekday() == Weekday::Fri {
        if let Some(fire_ms) = local_time_utc_ms(tz, date, 9, 0) {
            collector.push_reminder(
                &day_key,
                AlertKindV1::FridayAlKahf,
                fire_ms,
                "سورة الكهف • Surah Al-Kahf".into(),
                "لا تنسَ قراءة سورة الكهف اليوم • Reminder to read Surah Al-Kahf this Friday".into(),
            )?;
        }
    }

    if prefs.sunnah_mon_thu_enabled && matches!(date.weekday(), Weekday::Sun | Weekday::Wed) {
        if let Some(fire_ms) = local_time_utc_ms(tz, date, 20, 0) {
            let (title, body) = if date.weekday() == Weekday::Sun {
                ("صيام الإثنين • Monday Sunnah Fast", "غداً الإثنين — تذكير بسنة الصيام • Tomorrow is Monday — Sunnah fasting reminder")
            } else {
                ("صيام الخميس • Thursday Sunnah Fast", "غداً الخميس — تذكير بسنة الصيام • Tomorrow is Thursday — Sunnah fasting reminder")
            };
            collector.push_reminder(&day_key, AlertKindV1::SunnahMonThu, fire_ms, title.into(), body.into())?;
        }
    }

    if prefs.white_days_enabled {
        let hijri = to_hijri_with_offset(date.year(), date.month() as u8, date.day() as u8, hijri_offset)?;
        if (12..=14).contains(&hijri.day) {
            if let Some(fire_ms) = local_time_utc_ms(tz, date, 20, 0) {
                let month_ar = month_name_ar(hijri.month)?;
                let fasting_day = format_digits(&(u16::from(hijri.day) + 1).to_string(), prefs.digit_mode);
                collector.push_reminder(
                    &day_key,
                    AlertKindV1::WhiteDays,
                    fire_ms,
                    format!("صيام الأيام البيض ({fasting_day} {month_ar}) • White Days Fast"),
                    format!("غداً {fasting_day} {month_ar} — تذكير بصيام الأيام البيض • Tomorrow is {fasting_day} Hijri — White Days fasting reminder"),
                )?;
            }
        }
    }

    if prefs.athkar_enabled {
        collector.push_reminder(
            &day_key,
            AlertKindV1::AthkarMorning,
            times.fajr + 15 * 60_000,
            "أذكار الصباح • Morning Athkar".into(),
            "وقت أذكار الصباح • Time for Morning Athkar".into(),
        )?;
        collector.push_reminder(
            &day_key,
            AlertKindV1::AthkarEvening,
            times.asr + 15 * 60_000,
            "أذكار المساء • Evening Athkar".into(),
            "وقت أذكار المساء • Time for Evening Athkar".into(),
        )?;
    }
    Ok(())
}

/// Pure deterministic `<=58`-slot priority-budget alert planner.
pub fn plan_alerts_v1(req: &AlertPlanRequestV1) -> CoreResult<AlertPlanV1> {
    let tz = Tz::from_str(&req.tz_id).map_err(|_| CoreError::Timezone(req.tz_id.clone()))?;
    let now_dt = DateTime::from_timestamp_millis(req.now_utc_ms)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid epoch ms: {}", req.now_utc_ms)))?
        .with_timezone(&tz);

    let hard_cap = usize::from(req.max_slots).min(MAX_ALERT_SLOTS);
    let horizon = req.horizon_days.clamp(1, MAX_HORIZON_DAYS);
    let pre_min = req.preferences.pre_adhan_minutes.min(60);
    let hijri_offset = clamp_hijri_offset(req.preferences.hijri_offset);
    let start_date = now_dt.date_naive();

    let mut collector = CandidateCollector::new(req);
    for offset in 0..i64::from(horizon) {
        collect_day_candidates(&mut collector, tz, start_date + Duration::days(offset), pre_min, hijri_offset)?;
    }

    let total_candidates = collector.slots.len() as u32;
    collector.slots.sort_by(|a, b| {
        a.priority
            .cmp(&b.priority)
            .then_with(|| a.trigger_utc_ms.cmp(&b.trigger_utc_ms))
            .then_with(|| a.id.cmp(&b.id))
    });
    collector.slots.truncate(hard_cap);
    collector.slots.sort_by(|a, b| {
        a.trigger_utc_ms
            .cmp(&b.trigger_utc_ms)
            .then_with(|| a.id.cmp(&b.id))
    });

    let covered_days: BTreeSet<&str> = collector.slots.iter().map(|s| s.day_key.as_str()).collect();
    let ids_to_remove: Vec<String> = req
        .existing_pending_ids
        .iter()
        .filter(|id| is_managed_alert_id(id))
        .cloned()
        .collect::<BTreeSet<_>>()
        .into_iter()
        .collect();

    Ok(AlertPlanV1 {
        schema_version: ALERT_PLAN_SCHEMA_VERSION,
        generated_at_utc_ms: req.now_utc_ms,
        tz_id: req.tz_id.clone(),
        max_slots: hard_cap as u16,
        total_candidates,
        horizon_days_covered: covered_days.len() as u16,
        slots: collector.slots,
        ids_to_remove,
    })
}

/// Serialize a planned alert schedule to canonical pretty JSON.
pub fn plan_alerts_v1_json(req: &AlertPlanRequestV1) -> CoreResult<String> {
    Ok(serde_json::to_string_pretty(&plan_alerts_v1(req)?)?)
}
