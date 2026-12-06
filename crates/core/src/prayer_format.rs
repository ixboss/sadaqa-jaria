//! Qibla great-circle bearing/distance and unified 12h Western/Arabic-Indic formatter.

use crate::prayer_math::{deg_to_rad, rad_to_deg};
use crate::prayer_types::Coordinates;
use crate::{CoreError, CoreResult};
use chrono::{DateTime, Timelike};
use chrono_tz::Tz;
use std::str::FromStr;

pub const KAABA_LAT: f64 = 21.4225;
pub const KAABA_LNG: f64 = 39.8262;
const EARTH_MEAN_RADIUS_KM: f64 = 6371.0088;
const ARABIC_INDIC_DIGITS: [char; 10] = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];

/// Initial great-circle bearing in degrees `[0, 360)` clockwise from North to the Kaaba.
pub fn qibla_bearing(coords: Coordinates) -> CoreResult<f64> {
    let c = coords.validate()?;
    let phi1 = deg_to_rad(c.lat);
    let phi2 = deg_to_rad(KAABA_LAT);
    let d_lambda = deg_to_rad(KAABA_LNG - c.lng);
    let theta = (d_lambda.sin() * phi2.cos())
        .atan2(phi1.cos() * phi2.sin() - phi1.sin() * phi2.cos() * d_lambda.cos());
    Ok((rad_to_deg(theta) + 360.0) % 360.0)
}

/// Great-circle haversine distance in kilometers to the Kaaba.
pub fn distance_to_kaaba_km(coords: Coordinates) -> CoreResult<f64> {
    let c = coords.validate()?;
    let phi1 = deg_to_rad(c.lat);
    let phi2 = deg_to_rad(KAABA_LAT);
    let d_phi = deg_to_rad(KAABA_LAT - c.lat);
    let d_lambda = deg_to_rad(KAABA_LNG - c.lng);
    let a = ((d_phi / 2.0).sin().powi(2) + phi1.cos() * phi2.cos() * (d_lambda / 2.0).sin().powi(2))
        .clamp(0.0, 1.0);
    Ok(2.0 * EARTH_MEAN_RADIUS_KM * a.sqrt().asin())
}

/// Convert Western ASCII digits (`0..9`) to Arabic-Indic digits (`٠..٩`).
pub fn to_arabic_indic_digits(input: &str) -> String {
    input
        .chars()
        .map(|ch| match ch {
            '0'..='9' => ARABIC_INDIC_DIGITS[(ch as u8 - b'0') as usize],
            other => other,
        })
        .collect()
}

/// Format `(hour24, minute)` as unified 12h `h:mm AM/PM` (Western default, optional `١٢٣`).
pub fn format_hm_12h(hour24: u32, minute: u32, use_arabic_indic_digits: bool) -> String {
    let h24 = hour24 % 24;
    let period = if h24 >= 12 { "PM" } else { "AM" };
    let h12 = if h24 % 12 == 0 { 12 } else { h24 % 12 };
    let western = format!("{h12}:{:02} {period}", minute % 60);
    if use_arabic_indic_digits {
        to_arabic_indic_digits(&western)
    } else {
        western
    }
}

/// Format a UTC epoch-ms instant in `tz_name` as unified 12h `h:mm AM/PM`.
pub fn format_time_12h(
    epoch_ms: i64,
    tz_name: &str,
    use_arabic_indic_digits: bool,
) -> CoreResult<String> {
    let tz = Tz::from_str(tz_name).map_err(|_| CoreError::Timezone(tz_name.to_string()))?;
    let dt = DateTime::from_timestamp_millis(epoch_ms)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid epoch ms: {epoch_ms}")))?
        .with_timezone(&tz);
    Ok(format_hm_12h(dt.hour(), dt.minute(), use_arabic_indic_digits))
}

/// Parse `"HH:MM"` / `"HH:MM:SS"` / `"h:mm AM/PM"` (Western or Arabic-Indic digits) into 12h `h:mm AM/PM`.
pub fn to_12h(input: &str, use_arabic_indic_digits: bool) -> Option<String> {
    let normalized: String = input
        .trim()
        .chars()
        .map(|ch| match ch {
            '٠'..='٩' => char::from(b'0' + (ch as u32 - '٠' as u32) as u8),
            other => other,
        })
        .collect();
    if normalized.is_empty() {
        return None;
    }
    let upper = normalized.to_ascii_uppercase();
    let (time_part, meridiem) = if let Some(rest) = upper.strip_suffix("AM") {
        (rest.trim(), Some("AM"))
    } else if let Some(rest) = upper.strip_suffix("PM") {
        (rest.trim(), Some("PM"))
    } else {
        (upper.as_str(), None)
    };
    let mut parts = time_part.split(':');
    let h: u32 = parts.next()?.parse().ok()?;
    let m: u32 = parts.next()?.parse().ok()?;
    if let Some(s_str) = parts.next() {
        let s: u32 = s_str.parse().ok()?;
        if s > 59 {
            return None;
        }
    }
    if parts.next().is_some() || m > 59 {
        return None;
    }
    let out = match meridiem {
        Some(mer) => {
            if !(1..=12).contains(&h) {
                return None;
            }
            let western = format!("{h}:{m:02} {mer}");
            if use_arabic_indic_digits {
                to_arabic_indic_digits(&western)
            } else {
                western
            }
        }
        None => {
            if h > 23 {
                return None;
            }
            format_hm_12h(h, m, use_arabic_indic_digits)
        }
    };
    Some(out)
}
