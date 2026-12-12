mod api_snap;

use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, ExitCode};

fn workspace_root() -> Result<PathBuf, String> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    manifest_dir
        .parent()
        .map(Path::to_path_buf)
        .ok_or_else(|| "xtask manifest has no parent workspace root".to_string())
}

fn cdylib_filename() -> &'static str {
    if cfg!(target_os = "macos") {
        "libsadaqa_core.dylib"
    } else if cfg!(target_os = "windows") {
        "sadaqa_core.dll"
    } else {
        "libsadaqa_core.so"
    }
}

fn bin_filename(name: &str) -> String {
    if cfg!(target_os = "windows") {
        format!("{name}.exe")
    } else {
        name.to_string()
    }
}

fn run_checked(cmd: &mut Command, label: &str) -> Result<(), String> {
    let status = cmd
        .status()
        .map_err(|err| format!("failed to spawn {label}: {err}"))?;
    if !status.success() {
        return Err(format!("{label} exited with status {status}"));
    }
    Ok(())
}

fn run_bindgen(root: &Path) -> Result<(), String> {
    let cargo = env::var("CARGO").unwrap_or_else(|_| "cargo".to_string());
    run_checked(
        Command::new(&cargo)
            .current_dir(root)
            .args(["build", "-p", "sadaqa-core", "--lib", "--bin", "uniffi-bindgen"]),
        "cargo build sadaqa-core + uniffi-bindgen",
    )?;

    let debug_dir = root.join("target").join("debug");
    let lib_path = debug_dir.join(cdylib_filename());
    let bindgen_bin = debug_dir.join(bin_filename("uniffi-bindgen"));

    if !lib_path.is_file() {
        return Err(format!("compiled cdylib not found at {}", lib_path.display()));
    }
    if !bindgen_bin.is_file() {
        return Err(format!(
            "compiled uniffi-bindgen binary not found at {}",
            bindgen_bin.display()
        ));
    }

    let bindings_root = root.join("target").join("uniffi-bindings");
    for lang in ["swift", "kotlin"] {
        let out_dir = bindings_root.join(lang);
        if out_dir.exists() {
            fs::remove_dir_all(&out_dir)
                .map_err(|err| format!("failed to clean {}: {err}", out_dir.display()))?;
        }
        fs::create_dir_all(&out_dir)
            .map_err(|err| format!("failed to create {}: {err}", out_dir.display()))?;

        run_checked(
            Command::new(&bindgen_bin)
                .current_dir(root)
                .args([
                    "generate",
                    "--library",
                    &lib_path.to_string_lossy(),
                    "--language",
                    lang,
                    "--out-dir",
                    &out_dir.to_string_lossy(),
                ]),
            &format!("uniffi-bindgen ({lang})"),
        )?;
        println!("generated {lang} bindings -> {}", out_dir.display());
    }

    Ok(())
}

fn usage() {
    eprintln!("Usage:");
    eprintln!("  cargo xtask bindgen            Build sadaqa-core and generate Swift + Kotlin bindings under target/uniffi-bindings/");
    eprintln!("  cargo xtask api-snap           Generate/update contract/api.snap from crates/core UniFFI surface");
    eprintln!("  cargo xtask api-snap --check   Verify contract/api.snap matches crates/core UniFFI surface (CI diff-gate)");
}

fn main() -> ExitCode {
    let args: Vec<String> = env::args().skip(1).collect();
    let root = match workspace_root() {
        Ok(r) => r,
        Err(err) => {
            eprintln!("error: {err}");
            return ExitCode::FAILURE;
        }
    };

    let result = match args.first().map(String::as_str) {
        Some("bindgen") => {
            if args.len() > 1 {
                Err("unexpected arguments to `bindgen`".to_string())
            } else {
                run_bindgen(&root)
            }
        }
        Some("api-snap") => match args.get(1).map(String::as_str) {
            None => api_snap::write_snapshot(&root),
            Some("--check") if args.len() == 2 => api_snap::check_snapshot(&root),
            _ => Err("usage: cargo xtask api-snap [--check]".to_string()),
        },
        _ => {
            usage();
            return ExitCode::FAILURE;
        }
    };

    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(err) => {
            eprintln!("error: {err}");
            ExitCode::FAILURE
        }
    }
}
