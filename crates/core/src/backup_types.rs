//! `.sadaqa` v1 backup DTOs, canonical SHA-256 checksum, and strict validation.
//!
//! Field names match iOS V1.0 (`V2SadaqaBackupEnvelope` / `V2SadaqaBackupPayload`
//! / `V2AyahNote`) verbatim for cross-platform interoperability.

use crate::sha256::sha256_hex;
use crate::{CoreError, CoreResult, SalahName, SalahStatus};
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

pub const SADAQA_BACKUP_FORMAT: &str = "sadaqa";
pub const SADAQA_BACKUP_SCHEMA_VERSION: u32 = 1;
pub const MAX_BACKUP_PAYLOAD_BYTES: usize = 50 * 1024 * 1024;

const FORBIDDEN_XSS_TOKENS: &[&str] = &[
    "<script",
    "</script",
    "javascript:",
    "onerror=",
    "onload=",
    "<iframe",
    "<svg",
    "<object",
    "<embed",
    "data:text/html",
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupBookmarkV1 {
    pub uuid: String,
    pub page: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub line_number: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ayah_number: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub label_ar: Option<String>,
    pub created_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupSalahEntryV1 {
    pub uuid: String,
    pub day_key: String,
    pub prayer_name: SalahName,
    pub status: SalahStatus,
    pub logged_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupKhatmahPlanV1 {
    pub target_days: u32,
    pub completed_pages: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupPreferencesV1 {
    pub use_arabic_indic_digits: bool,
    pub hijri_offset_days: i32,
    pub hijri_maghrib_rollover: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupAyahNoteV1 {
    pub id: String,
    pub surah_number: u32,
    pub ayah_number: u32,
    pub page_number: u32,
    pub text: String,
    pub created_at: i64,
    pub updated_at: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupAyahHighlightV1 {
    pub id: String,
    pub surah_number: u32,
    pub ayah_number: u32,
    pub page_number: u32,
    pub color_key: String,
    pub created_at: i64,
    pub updated_at: i64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct BackupExemptionRangeV1 {
    pub uuid: String,
    pub start_date: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub end_date: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reason: Option<String>,
    pub created_at: i64,
    pub updated_at: i64,
    pub deleted: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SadaqaBackupPayloadV1 {
    pub exported_at_ms: i64,
    pub bookmarks: Vec<BackupBookmarkV1>,
    pub salah_log: Vec<BackupSalahEntryV1>,
    pub khatmah: BackupKhatmahPlanV1,
    pub preferences: BackupPreferencesV1,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ayah_notes: Option<Vec<BackupAyahNoteV1>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub ayah_highlights: Option<Vec<BackupAyahHighlightV1>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub exemption_ranges: Option<Vec<BackupExemptionRangeV1>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub extra_preferences: Option<BTreeMap<String, String>>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct SadaqaBackupEnvelopeV1 {
    pub format: String,
    pub schema_version: u32,
    pub sha256: String,
    pub payload: SadaqaBackupPayloadV1,
}

/// Compute canonical sorted-key compact JSON SHA-256 hex digest of `payload`.
pub fn compute_payload_sha256(payload: &SadaqaBackupPayloadV1) -> CoreResult<String> {
    let canonical_value = serde_json::to_value(payload)?;
    let canonical_bytes = serde_json::to_vec(&canonical_value)?;
    Ok(sha256_hex(&canonical_bytes))
}

fn validate_identifier(value: &str, field: &str) -> CoreResult<()> {
    if value.trim().is_empty() {
        return Err(CoreError::InvalidInput(format!("empty {field}")));
    }
    if value.chars().any(|c| (c as u32) < 0x20 || (c as u32) == 0x7F) {
        return Err(CoreError::InvalidInput(format!(
            "control character in {field}"
        )));
    }
    if value.starts_with('/')
        || value.starts_with('\\')
        || value.contains("../")
        || value.contains("..\\")
        || value.split(['/', '\\']).any(|seg| seg == "..")
    {
        return Err(CoreError::InvalidInput(format!(
            "path traversal in {field}"
        )));
    }
    Ok(())
}

/// Validate raw `.sadaqa` v1 JSON text (size, XSS, schema, SHA-256, record bounds).
pub fn validate_sadaqa_backup_v1(raw_json: &str) -> CoreResult<SadaqaBackupEnvelopeV1> {
    if raw_json.len() > MAX_BACKUP_PAYLOAD_BYTES {
        return Err(CoreError::InvalidInput(format!(
            "backup payload exceeds {} bytes: {}",
            MAX_BACKUP_PAYLOAD_BYTES,
            raw_json.len()
        )));
    }
    let lowered = raw_json.to_ascii_lowercase();
    for token in FORBIDDEN_XSS_TOKENS {
        if lowered.contains(token) {
            return Err(CoreError::InvalidInput(
                "unsafe HTML/script content detected in backup".into(),
            ));
        }
    }

    let envelope: SadaqaBackupEnvelopeV1 = serde_json::from_str(raw_json)?;
    if envelope.format != SADAQA_BACKUP_FORMAT
        || envelope.schema_version != SADAQA_BACKUP_SCHEMA_VERSION
    {
        return Err(CoreError::InvalidInput(format!(
            "unsupported backup format/version: {} v{}",
            envelope.format, envelope.schema_version
        )));
    }

    let expected_sha = compute_payload_sha256(&envelope.payload)?;
    if expected_sha != envelope.sha256.to_ascii_lowercase() {
        return Err(CoreError::InvalidInput(
            "backup SHA-256 checksum mismatch".into(),
        ));
    }

    if !(1..=365).contains(&envelope.payload.khatmah.target_days)
        || envelope.payload.khatmah.completed_pages > 604
    {
        return Err(CoreError::InvalidInput("khatmah plan out of bounds".into()));
    }
    if !(-3..=3).contains(&envelope.payload.preferences.hijri_offset_days) {
        return Err(CoreError::InvalidInput(
            "hijriOffsetDays out of bounds".into(),
        ));
    }

    for bm in &envelope.payload.bookmarks {
        validate_identifier(&bm.uuid, "bookmark.uuid")?;
        if !(1..=604).contains(&bm.page) {
            return Err(CoreError::InvalidInput("bookmark page out of range".into()));
        }
        if let Some(line) = bm.line_number
            && !(1..=15).contains(&line)
        {
            return Err(CoreError::InvalidInput(
                "bookmark lineNumber out of range".into(),
            ));
        }
        if let Some(ayah) = bm.ayah_number
            && !(1..=6236).contains(&ayah)
        {
            return Err(CoreError::InvalidInput(
                "bookmark ayahNumber out of range".into(),
            ));
        }
    }

    for entry in &envelope.payload.salah_log {
        validate_identifier(&entry.uuid, "salahLog.uuid")?;
        validate_identifier(&entry.day_key, "salahLog.dayKey")?;
    }

    if let Some(notes) = &envelope.payload.ayah_notes {
        for note in notes {
            validate_identifier(&note.id, "ayahNote.id")?;
            if !(1..=114).contains(&note.surah_number) || note.ayah_number == 0 {
                return Err(CoreError::InvalidInput(
                    "ayahNote surah/ayah out of range".into(),
                ));
            }
            if !(1..=604).contains(&note.page_number) {
                return Err(CoreError::InvalidInput(
                    "ayahNote pageNumber out of range".into(),
                ));
            }
            if note.text.trim().is_empty() {
                return Err(CoreError::InvalidInput("empty ayahNote text".into()));
            }
        }
    }

    if let Some(highlights) = &envelope.payload.ayah_highlights {
        for hl in highlights {
            validate_identifier(&hl.id, "ayahHighlight.id")?;
            if !(1..=114).contains(&hl.surah_number) || hl.ayah_number == 0 {
                return Err(CoreError::InvalidInput(
                    "ayahHighlight surah/ayah out of range".into(),
                ));
            }
            if !(1..=604).contains(&hl.page_number) {
                return Err(CoreError::InvalidInput(
                    "ayahHighlight pageNumber out of range".into(),
                ));
            }
            if !matches!(
                hl.color_key.as_str(),
                "gold" | "emerald" | "rose" | "sky" | "amber" | "none"
            ) {
                return Err(CoreError::InvalidInput(
                    "invalid ayahHighlight colorKey".into(),
                ));
            }
        }
    }

    if let Some(ranges) = &envelope.payload.exemption_ranges {
        for r in ranges {
            validate_identifier(&r.uuid, "exemptionRange.uuid")?;
            validate_identifier(&r.start_date, "exemptionRange.startDate")?;
        }
    }

    Ok(envelope)
}
