//! Frozen V1.0 Quran audio reciter catalog and offline cache path contract.
//!
//! Matches the 6 curated EveryAyah reciters shipped in iOS V1.0
//! (`V2QuranAudioPlayer.swift`) and freezes deterministic relative offline
//! cache paths (`audio/<reciter_id>/<surah_3d><ayah_3d>.mp3`).

use crate::{CoreError, CoreResult};
use serde::{Deserialize, Serialize};

pub const AUDIO_CATALOG_SCHEMA_VERSION: u32 = 1;
pub const EVERYAYAH_BASE_URL: &str = "https://everyayah.com/data";

/// Exact Hafs / Uthmani ayah count for each of the 114 surahs (total: 6,236).
pub const SURAH_AYAH_COUNTS: [u16; 114] = [
    7, 286, 200, 176, 120, 165, 206, 75, 129, 109, // 1..=10
    123, 111, 43, 52, 99, 128, 111, 110, 98, 135, // 11..=20
    112, 78, 118, 64, 77, 227, 93, 88, 69, 60, // 21..=30
    34, 30, 73, 54, 45, 83, 182, 88, 75, 85, // 31..=40
    54, 53, 89, 59, 37, 35, 38, 29, 18, 45, // 41..=50
    60, 49, 62, 55, 78, 96, 29, 22, 24, 13, // 51..=60
    14, 11, 11, 18, 12, 12, 30, 52, 52, 44, // 61..=70
    28, 28, 20, 56, 40, 31, 50, 40, 46, 42, // 71..=80
    29, 19, 36, 25, 22, 17, 19, 26, 30, 20, // 81..=90
    15, 21, 11, 8, 8, 19, 5, 8, 8, 11, // 91..=100
    11, 8, 3, 9, 5, 4, 7, 3, 6, 3, // 101..=110
    5, 4, 5, 6, // 111..=114
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, uniffi::Record)]
pub struct AudioReciterV1 {
    pub id: String,
    pub arabic_name: String,
    pub english_name: String,
    pub everyayah_folder: String,
    pub bitrate_kbps: u16,
}

struct FrozenReciterSpec {
    id: &'static str,
    arabic_name: &'static str,
    english_name: &'static str,
    everyayah_folder: &'static str,
    bitrate_kbps: u16,
}

const FROZEN_RECITERS_V1: [FrozenReciterSpec; 6] = [
    FrozenReciterSpec {
        id: "Alafasy_128kbps",
        arabic_name: "مشاري راشد العفاسي",
        english_name: "Mishary Alafasy",
        everyayah_folder: "Alafasy_128kbps",
        bitrate_kbps: 128,
    },
    FrozenReciterSpec {
        id: "Husary_128kbps",
        arabic_name: "محمود خليل الحصري",
        english_name: "Mahmoud Al-Husary",
        everyayah_folder: "Husary_128kbps",
        bitrate_kbps: 128,
    },
    FrozenReciterSpec {
        id: "Minshawy_Murattal_128kbps",
        arabic_name: "محمد صديق المنشاوي",
        english_name: "Muhammad Al-Minshawi",
        everyayah_folder: "Minshawy_Murattal_128kbps",
        bitrate_kbps: 128,
    },
    FrozenReciterSpec {
        id: "Abdul_Basit_Murattal_192kbps",
        arabic_name: "عبد الباسط عبد الصمد",
        english_name: "Abdul Basit",
        everyayah_folder: "Abdul_Basit_Murattal_192kbps",
        bitrate_kbps: 192,
    },
    FrozenReciterSpec {
        id: "Abdurrahmaan_As-Sudais_192kbps",
        arabic_name: "عبد الرحمن السديس",
        english_name: "Abdurrahman As-Sudais",
        everyayah_folder: "Abdurrahmaan_As-Sudais_192kbps",
        bitrate_kbps: 192,
    },
    FrozenReciterSpec {
        id: "MaherAlMuaiqly128kbps",
        arabic_name: "ماهر المعيقلي",
        english_name: "Maher Al-Muaiqly",
        everyayah_folder: "MaherAlMuaiqly128kbps",
        bitrate_kbps: 128,
    },
];

impl FrozenReciterSpec {
    fn to_record(&self) -> AudioReciterV1 {
        AudioReciterV1 {
            id: self.id.to_string(),
            arabic_name: self.arabic_name.to_string(),
            english_name: self.english_name.to_string(),
            everyayah_folder: self.everyayah_folder.to_string(),
            bitrate_kbps: self.bitrate_kbps,
        }
    }
}

/// Return the frozen 6 curated EveryAyah reciters in canonical V1.0 order.
pub fn list_reciters_v1() -> Vec<AudioReciterV1> {
    FROZEN_RECITERS_V1
        .iter()
        .map(FrozenReciterSpec::to_record)
        .collect()
}

/// Look up a single frozen reciter by exact ID.
pub fn find_reciter_v1(reciter_id: &str) -> CoreResult<AudioReciterV1> {
    let spec = find_reciter_spec(reciter_id)?;
    Ok(spec.to_record())
}

fn find_reciter_spec(reciter_id: &str) -> CoreResult<&'static FrozenReciterSpec> {
    if reciter_id.trim().is_empty() {
        return Err(CoreError::InvalidInput(
            "reciter_id must not be empty".to_string(),
        ));
    }
    FROZEN_RECITERS_V1
        .iter()
        .find(|spec| spec.id == reciter_id)
        .ok_or_else(|| CoreError::NotFound(format!("unknown reciter_id: {reciter_id}")))
}

/// Return the canonical Hafs/Uthmani ayah count for `surah` (1..=114).
pub fn surah_ayah_count(surah: u32) -> CoreResult<u32> {
    if !(1..=114).contains(&surah) {
        return Err(CoreError::InvalidInput(format!(
            "surah must be in 1..=114, got {surah}"
        )));
    }
    let idx = (surah - 1) as usize;
    SURAH_AYAH_COUNTS
        .get(idx)
        .map(|&count| u32::from(count))
        .ok_or_else(|| CoreError::InvalidInput(format!("surah index out of bounds: {surah}")))
}

fn validate_surah_and_ayah(surah: u32, ayah: u32) -> CoreResult<()> {
    let max_ayah = surah_ayah_count(surah)?;
    if ayah == 0 || ayah > max_ayah {
        return Err(CoreError::InvalidInput(format!(
            "ayah must be in 1..={max_ayah} for surah {surah}, got {ayah}"
        )));
    }
    Ok(())
}

/// Build the deterministic relative offline cache path:
/// `audio/<reciter_id>/<surah_3d><ayah_3d>.mp3`.
pub fn resolve_ayah_audio_path_v1(reciter_id: &str, surah: u32, ayah: u32) -> CoreResult<String> {
    let spec = find_reciter_spec(reciter_id)?;
    validate_surah_and_ayah(surah, ayah)?;
    Ok(format!("audio/{}/{surah:03}{ayah:03}.mp3", spec.id))
}

/// Build the canonical EveryAyah HTTPS download URL for a frozen reciter and ayah.
pub fn resolve_everyayah_url_v1(reciter_id: &str, surah: u32, ayah: u32) -> CoreResult<String> {
    let spec = find_reciter_spec(reciter_id)?;
    validate_surah_and_ayah(surah, ayah)?;
    Ok(format!(
        "{EVERYAYAH_BASE_URL}/{}/{surah:03}{ayah:03}.mp3",
        spec.everyayah_folder
    ))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn surah_ayah_counts_sum_to_6236() {
        let total: u32 = SURAH_AYAH_COUNTS.iter().map(|&n| u32::from(n)).sum();
        assert_eq!(total, 6236);
        assert_eq!(SURAH_AYAH_COUNTS.len(), 114);
    }
}
