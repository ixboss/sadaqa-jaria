#!/usr/bin/env node
// enable-ios-rust-link.mjs — idempotently toggle SadaqaCoreFFI.xcframework +
// Core/V2/Generated linking in apps/ios-native/project.yml so `xcodegen generate`
// works cleanly both before and after running scripts/build-ios-xcframework.sh.
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const ROOT = resolve(HERE, '..');
const PROJECT_YML = join(ROOT, 'apps', 'ios-native', 'project.yml');
const XCFRAMEWORK = join(ROOT, 'apps', 'ios-native', 'Frameworks', 'SadaqaCoreFFI.xcframework');
const GENERATED_SWIFT = join(ROOT, 'apps', 'ios-native', 'Core', 'V2', 'Generated', 'sadaqa_core.swift');

const disable = process.argv.includes('--disable');
const force = process.argv.includes('--force');

if (!disable && !force) {
  if (!existsSync(XCFRAMEWORK)) {
    console.error(`ERROR: missing ${XCFRAMEWORK} — run ./scripts/build-ios-xcframework.sh first (or pass --disable)`);
    process.exit(1);
  }
  if (!existsSync(GENERATED_SWIFT)) {
    console.error(`ERROR: missing ${GENERATED_SWIFT} — run ./scripts/build-ios-xcframework.sh first`);
    process.exit(1);
  }
}

const srcBlock = disable
  ? [
      '      # BEGIN:RUST_FFI_SOURCES',
      '      - path: Core',
      '        excludes:',
      '          - "V2/Generated/**"',
      '      # END:RUST_FFI_SOURCES',
    ].join('\n')
  : [
      '      # BEGIN:RUST_FFI_SOURCES',
      '      - path: Core',
      '      # END:RUST_FFI_SOURCES',
    ].join('\n');

const depBlock = disable
  ? [
      '      # BEGIN:RUST_FFI_DEPS',
      '      # END:RUST_FFI_DEPS',
    ].join('\n')
  : [
      '      # BEGIN:RUST_FFI_DEPS',
      '      - framework: Frameworks/SadaqaCoreFFI.xcframework',
      '        embed: false',
      '      # END:RUST_FFI_DEPS',
    ].join('\n');

const current = readFileSync(PROJECT_YML, 'utf8');
const srcRe = /      # BEGIN:RUST_FFI_SOURCES[\s\S]*?      # END:RUST_FFI_SOURCES/;
const depRe = /      # BEGIN:RUST_FFI_DEPS[\s\S]*?      # END:RUST_FFI_DEPS/;
if (!srcRe.test(current) || !depRe.test(current)) {
  console.error('ERROR: RUST_FFI markers missing in apps/ios-native/project.yml');
  process.exit(1);
}

const next = current.replace(srcRe, srcBlock).replace(depRe, depBlock);
writeFileSync(PROJECT_YML, next, 'utf8');
console.log(`OK: iOS Rust FFI link ${disable ? 'disabled' : 'enabled'} in apps/ios-native/project.yml`);
