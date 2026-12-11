#!/usr/bin/env bash
# ============================================================================
# scripts/prelaunch-gate.sh — Deterministic App Store Pre-Launch Compliance Gate
# Enforces GM-02 Pillar 2 & Pillar 6 invariants in <2s on Linux/macOS:
#   (a) Zero secrets or sensitive credential files tracked in repo
#   (b) Zero CLGeocoder calls, hardcoded IPv4 literals, Android/Play mentions,
#       coming-soon/beta placeholders, third-party analytics SDKs, or unused
#       permissions/entitlements in apps/ios-native/
#   (c) V2.0 / V1.1 hidden-feature exclusion guard (Apple Guideline 2.3.1)
#   (d) Valid PrivacyInfo.xcprivacy wired in BOTH SadaqaJaria + PrayerWidgets
#   (e) Bilingual AR+EN privacy.html & support.html in GitHub Pages root
# ============================================================================
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

FAILURES=0

pass() { printf '  [PASS] %s\n' "$1"; }
fail() { printf '  [FAIL] %b\n' "$1" >&2; FAILURES=$((FAILURES + 1)); }

echo "==> GM-02 Pre-Launch Compliance Gate (sadaqa-jaria)"

# ----------------------------------------------------------------------------
# (a) Zero secrets & forbidden secret files in tracked repo
# ----------------------------------------------------------------------------
BAD_FILES="$(git ls-files | grep -E '(^|/)\.env(\.|$)|\.p12$|\.mobileprovision$|\.pem$|\.key$|^secrets/' || true)"
if [[ -n "$BAD_FILES" ]]; then
  fail "(a) Tracked secret/credential files detected: $BAD_FILES"
else
  pass "(a) Zero tracked .env/key/cert files"
fi

SECRET_REGEX='AKIA[0-9A-Z]{16}|ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk_live_[A-Za-z0-9]{16,}|-----BEGIN (RSA |EC |DSA |OPENSSH )?PRIVATE KEY-----'
SECRET_HITS="$(git ls-files | grep -v '^scripts/prelaunch-gate\.sh$' | xargs -r grep -nE "$SECRET_REGEX" 2>/dev/null || true)"
if [[ -n "$SECRET_HITS" ]]; then
  fail "(a) Potential hardcoded secret found:\n$SECRET_HITS"
else
  pass "(a) Zero hardcoded secret patterns in tracked repo"
fi

# ----------------------------------------------------------------------------
# (b) apps/ios-native/ hygiene: CLGeocoder, IPv4, Android, placeholders, SDKs,
#     unused permissions/entitlements, TARGETED_DEVICE_FAMILY, AR/EN location
# ----------------------------------------------------------------------------
IOS_CODE_FILES=()
while IFS= read -r f; do
  IOS_CODE_FILES+=("$f")
done < <(find apps/ios-native -type f \( -name '*.swift' -o -name '*.yml' -o -name '*.plist' -o -name '*.entitlements' \) | sort)

# (b1) Zero active CLGeocoder calls (ignore comments explicitly stating "zero CLGeocoder")
CLGEO_HITS="$(grep -nE 'CLGeocoder' "${IOS_CODE_FILES[@]}" | grep -vE ':[0-9]+:[[:space:]]*//' || true)"
if [[ -n "$CLGEO_HITS" ]]; then
  fail "(b) Active CLGeocoder usage detected in apps/ios-native/:\n$CLGEO_HITS"
else
  pass "(b) Zero CLGeocoder calls in apps/ios-native/"
fi

# (b2) Zero hardcoded IPv4 literals in apps/ios-native/
IPV4_HITS="$(grep -nE '\b([0-9]{1,3}\.){3}[0-9]{1,3}\b' "${IOS_CODE_FILES[@]}" || true)"
if [[ -n "$IPV4_HITS" ]]; then
  fail "(b) Hardcoded IPv4 literal detected in apps/ios-native/:\n$IPV4_HITS"
else
  pass "(b) Zero hardcoded IPv4 literals in apps/ios-native/"
fi

# (b3) Zero Android / Google Play mentions in apps/ios-native/ code/config
ANDROID_HITS="$(grep -niE '\b(android|google play|play store)\b' "${IOS_CODE_FILES[@]}" || true)"
if [[ -n "$ANDROID_HITS" ]]; then
  fail "(b) Android / Play Store mention detected in apps/ios-native/:\n$ANDROID_HITS"
else
  pass "(b) Zero Android / Play Store mentions in apps/ios-native/"
fi

# (b4) Zero coming-soon / beta placeholders in apps/ios-native/ Swift/config
PLACEHOLDER_HITS="$(grep -niE 'coming soon|قريباً|قريبا|تحت التطوير|\bbeta\b' "${IOS_CODE_FILES[@]}" || true)"
if [[ -n "$PLACEHOLDER_HITS" ]]; then
  fail "(b) Beta / coming-soon placeholder detected in apps/ios-native/:\n$PLACEHOLDER_HITS"
else
  pass "(b) Zero beta / coming-soon placeholders in apps/ios-native/"
fi

# (b5) Zero third-party analytics / crash / ad SDKs in apps/ios-native/
SDK_HITS="$(grep -nE 'import[[:space:]]+(Firebase|Crashlytics|Sentry|Amplitude|Mixpanel|AppsFlyer|Adjust|FBSDK|GoogleMobileAds)|\b(FirebaseAnalytics|FirebaseCrashlytics|Crashlytics|Sentry|Amplitude|Mixpanel|AppsFlyer|AdjustSdk|FBSDKCoreKit|FacebookSDK|GoogleMobileAds)\b' "${IOS_CODE_FILES[@]}" || true)"
if [[ -n "$SDK_HITS" ]]; then
  fail "(b) Third-party analytics/crash/ad SDK detected in apps/ios-native/:\n$SDK_HITS"
else
  pass "(b) Zero third-party analytics/crash/ad SDKs (preserves Data Not Collected)"
fi

# (b6) Unused permissions/entitlements & required Info.plist keys
if grep -qE 'NSMotionUsageDescription|UIBackgroundModes' apps/ios-native/project.yml; then
  fail "(b) Unused permission/background mode present in apps/ios-native/project.yml"
else
  pass "(b) Zero unused permissions or background modes in project.yml"
fi

if grep -qE 'icloud-container-identifiers|ubiquity-container-identifiers' apps/ios-native/Support/Sadaqa.entitlements; then
  fail "(b) Unused iCloud/ubiquity entitlement present in Support/Sadaqa.entitlements"
else
  pass "(b) Zero unused entitlements in Support/Sadaqa.entitlements"
fi

if grep -q 'TARGETED_DEVICE_FAMILY: "1,2"' apps/ios-native/project.yml \
   && grep -q 'NSLocationWhenInUseUsageDescription:' apps/ios-native/project.yml \
   && grep 'NSLocationWhenInUseUsageDescription:' apps/ios-native/project.yml | grep -q 'تحديد' \
   && grep 'NSLocationWhenInUseUsageDescription:' apps/ios-native/project.yml | grep -q 'Used offline'; then
  pass "(b) TARGETED_DEVICE_FAMILY=1,2 and bilingual AR/EN NSLocationWhenInUseUsageDescription verified"
else
  fail "(b) Missing TARGETED_DEVICE_FAMILY=1,2 or bilingual AR/EN NSLocationWhenInUseUsageDescription in project.yml"
fi

# ----------------------------------------------------------------------------
# (c) V2.0 / V1.1 hidden-feature exclusion guard (Apple Guideline 2.3.1)
# ----------------------------------------------------------------------------
if grep -qE 'ATHAR_V2_0|ATHAR_V1_1' apps/ios-native/project.yml; then
  fail "(c) V1.1/V2.0 compile flag must NOT be enabled in apps/ios-native/project.yml"
else
  pass "(c) Zero V1.1/V2.0 hidden feature flags enabled in project.yml"
fi

if grep -q 'public static let isV11AudioReciterEnabled: Bool = true' apps/ios-native/App/V2/V2AppRootView.swift \
   && grep -q 'public static let isV20SpecialDaysEnabled: Bool = false' apps/ios-native/App/V2/V2AppRootView.swift \
   && grep -q 'public static let isV20ChallengeFajrAlarmEnabled: Bool = false' apps/ios-native/App/V2/V2AppRootView.swift; then
  pass "(c) V2ReleaseTrain guards enable V1.0 Audio Reciter & disable V2.0 in V1.0"
else
  fail "(c) V2ReleaseTrain compile-time exclusion guards missing or altered in V2AppRootView.swift"
fi

# ----------------------------------------------------------------------------
# (d) PrivacyInfo.xcprivacy validity & target wiring (main app + PrayerWidgets)
# ----------------------------------------------------------------------------
PRIVACY_FILE="apps/ios-native/Support/PrivacyInfo.xcprivacy"
if [[ ! -f "$PRIVACY_FILE" ]]; then
  fail "(d) Missing $PRIVACY_FILE"
else
  if python3 - "$PRIVACY_FILE" <<'PY'
import plistlib, sys
with open(sys.argv[1], 'rb') as f:
    doc = plistlib.load(f)
assert doc.get('NSPrivacyTracking') is False, 'NSPrivacyTracking must be false'
assert doc.get('NSPrivacyCollectedDataTypes') == [], 'NSPrivacyCollectedDataTypes must be empty'
apis = {item['NSPrivacyAccessedAPIType']: set(item['NSPrivacyAccessedAPITypeReasons']) for item in doc.get('NSPrivacyAccessedAPITypes', [])}
assert 'CA92.1' in apis.get('NSPrivacyAccessedAPICategoryUserDefaults', set()), 'UserDefaults CA92.1 missing'
assert 'C617.1' in apis.get('NSPrivacyAccessedAPICategoryFileTimestamp', set()), 'FileTimestamp C617.1 missing'
PY
  then
    pass "(d) PrivacyInfo.xcprivacy plist valid (NSPrivacyTracking=false, DataNotCollected, CA92.1 + C617.1)"
  else
    fail "(d) PrivacyInfo.xcprivacy failed plist/schema validation"
  fi
fi

if python3 - apps/ios-native/project.yml <<'PY'
import sys
text = open(sys.argv[1], 'r', encoding='utf-8').read()
app_idx = text.index('  SadaqaJaria:')
wid_idx = text.index('  PrayerWidgets:')
tst_idx = text.index('  SadaqaJariaTests:')
app_block = text[app_idx:wid_idx]
wid_block = text[wid_idx:tst_idx]
assert 'PrivacyInfo.xcprivacy' in app_block, 'PrivacyInfo.xcprivacy not wired in SadaqaJaria target'
assert 'PrivacyInfo.xcprivacy' in wid_block, 'PrivacyInfo.xcprivacy not wired in PrayerWidgets target'
PY
then
  pass "(d) PrivacyInfo.xcprivacy wired in BOTH SadaqaJaria and PrayerWidgets targets"
else
  fail "(d) PrivacyInfo.xcprivacy missing from SadaqaJaria or PrayerWidgets in project.yml"
fi

# ----------------------------------------------------------------------------
# (e) Legal & Support bilingual GitHub Pages files
# ----------------------------------------------------------------------------
for page in apps/web-desktop/privacy.html apps/web-desktop/support.html; do
  if [[ -s "$page" ]] && grep -q 'lang="ar"' "$page" && grep -q 'lang="en"' "$page"; then
    pass "(e) Bilingual AR+EN legal page verified: $page"
  else
    fail "(e) Missing or non-bilingual legal page: $page"
  fi
done

if [[ "$FAILURES" -gt 0 ]]; then
  echo "==> PRE-LAUNCH GATE FAILED ($FAILURES failure(s))" >&2
  exit 1
fi

echo "==> PRE-LAUNCH GATE PASSED (0 failures)"
