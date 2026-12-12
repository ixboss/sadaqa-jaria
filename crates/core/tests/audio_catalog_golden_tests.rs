use rusqlite::Connection;
use sadaqa_core::ffi::{CoreFfiError, SadaqaCore};
use sadaqa_core::{
    AUDIO_CATALOG_SCHEMA_VERSION, AudioReciterV1, CONTENT_SCHEMA_SQL, CoreError,
    EVERYAYAH_BASE_URL, list_reciters_v1, resolve_ayah_audio_path_v1, resolve_everyayah_url_v1,
};
use serde::Deserialize;
use tempfile::tempdir;

#[derive(Debug, Deserialize)]
struct GoldenSamplePath {
    reciter_id: String,
    surah: u32,
    ayah: u32,
    relative_path: String,
    everyayah_url: String,
}

#[derive(Debug, Deserialize)]
struct AudioCatalogGoldenFixture {
    schema_version: u32,
    everyayah_base_url: String,
    reciters: Vec<AudioReciterV1>,
    sample_paths: Vec<GoldenSamplePath>,
}

fn load_golden_fixture() -> AudioCatalogGoldenFixture {
    let raw = include_str!("golden/audio_catalog_v1.json");
    serde_json::from_str(raw).expect("valid audio_catalog_v1.json fixture")
}

fn open_test_core() -> (tempfile::TempDir, SadaqaCore) {
    let dir = tempdir().expect("tempdir");
    let content_path = dir.path().join("content.db");
    let user_path = dir.path().join("user.db");

    let conn = Connection::open(&content_path).expect("open content.db");
    conn.execute_batch(CONTENT_SCHEMA_SQL)
        .expect("init content schema");
    drop(conn);

    let core = SadaqaCore::open(
        content_path.to_string_lossy().to_string(),
        user_path.to_string_lossy().to_string(),
    )
    .expect("open SadaqaCore");
    (dir, core)
}

#[test]
fn frozen_audio_catalog_matches_golden_fixture_and_ffi() {
    let golden = load_golden_fixture();
    assert_eq!(golden.schema_version, AUDIO_CATALOG_SCHEMA_VERSION);
    assert_eq!(golden.everyayah_base_url, EVERYAYAH_BASE_URL);

    let reciters = list_reciters_v1();
    assert_eq!(reciters.len(), 6);
    assert_eq!(reciters, golden.reciters);

    let (_dir, core) = open_test_core();
    let ffi_reciters = core.list_reciters_v1().expect("ffi list_reciters_v1");
    assert_eq!(ffi_reciters, golden.reciters);

    for sample in &golden.sample_paths {
        let path = resolve_ayah_audio_path_v1(&sample.reciter_id, sample.surah, sample.ayah)
            .expect("resolve_ayah_audio_path_v1");
        assert_eq!(path, sample.relative_path);

        let ffi_path = core
            .resolve_ayah_audio_path_v1(sample.reciter_id.clone(), sample.surah, sample.ayah)
            .expect("ffi resolve_ayah_audio_path_v1");
        assert_eq!(ffi_path, sample.relative_path);

        let url = resolve_everyayah_url_v1(&sample.reciter_id, sample.surah, sample.ayah)
            .expect("resolve_everyayah_url_v1");
        assert_eq!(url, sample.everyayah_url);
    }
}

#[test]
fn invalid_reciter_and_surah_ayah_bounds_return_errors() {
    assert!(matches!(
        resolve_ayah_audio_path_v1("", 1, 1),
        Err(CoreError::InvalidInput(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("   ", 1, 1),
        Err(CoreError::InvalidInput(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("../Alafasy_128kbps", 1, 1),
        Err(CoreError::NotFound(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("unknown_reciter", 1, 1),
        Err(CoreError::NotFound(_))
    ));

    // Surah bounds: 1..=114
    assert!(matches!(
        resolve_ayah_audio_path_v1("Alafasy_128kbps", 0, 1),
        Err(CoreError::InvalidInput(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("Alafasy_128kbps", 115, 1),
        Err(CoreError::InvalidInput(_))
    ));

    // Ayah bounds: Surah 1 has 7 ayahs, Surah 2 has 286, Surah 114 has 6
    assert!(matches!(
        resolve_ayah_audio_path_v1("Alafasy_128kbps", 1, 0),
        Err(CoreError::InvalidInput(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("Alafasy_128kbps", 1, 8),
        Err(CoreError::InvalidInput(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("Alafasy_128kbps", 2, 287),
        Err(CoreError::InvalidInput(_))
    ));
    assert!(matches!(
        resolve_ayah_audio_path_v1("Alafasy_128kbps", 114, 7),
        Err(CoreError::InvalidInput(_))
    ));

    // Verify FFI error mapping
    let (_dir, core) = open_test_core();
    assert!(matches!(
        core.resolve_ayah_audio_path_v1("unknown".to_string(), 1, 1),
        Err(CoreFfiError::NotFound { .. })
    ));
    assert!(matches!(
        core.resolve_ayah_audio_path_v1("Alafasy_128kbps".to_string(), 1, 8),
        Err(CoreFfiError::InvalidInput { .. })
    ));
}
