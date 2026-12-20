CONFIGURATION=release_arm64
BUILD_NUMBER=""
OVERRIDE_XCODE=0
CONTINUE_ON_ERROR=0

usage() {
  cat <<EOF
Usage: $PROG [options]

Builds the Telegram IPA for AltStore with Make.py (bazel):
  1. Writes a build configuration with your bundle ID, Team ID and api_id/api_hash.
  2. Makes provisioning profiles for your bundle ID from build-system/fake-codesigning.
     They only satisfy the build. The build signs ad hoc, and AltStore signs the
     app again with your Apple account.
  3. Runs Make.py build and copies the IPA to $OUT.

Options:
  --build-number <n>    CFBundleVersion. AltStore sees a higher number as an update.
                        Default: commit count + build_number_offset (as upstream CI),
                        but at least one more than the newest IPA in $OUT.
  --configuration <c>   Make.py configuration. Default: $CONFIGURATION.
  --override-xcode      Build with the selected Xcode even if versions.json names another.
  --continue-on-error   Show all compile errors in one pass (bazel --keep_going).
  -h, --help            Show this help.

Settings (custom/local.env): TG_BUNDLE_ID, TG_TEAM_ID, TG_API_ID or TG_API_ID_REF,
TG_API_HASH or TG_API_HASH_REF, TG_BAZEL_CACHE, TG_BAZEL_USER_ROOT.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --build-number) BUILD_NUMBER="${2:?--build-number needs a value}"; shift 2 ;;
    --configuration) CONFIGURATION="${2:?--configuration needs a value}"; shift 2 ;;
    --override-xcode) OVERRIDE_XCODE=1; shift ;;
    --continue-on-error) CONTINUE_ON_ERROR=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) fail "unknown option: $1 (see $PROG --help)" ;;
  esac
done

cd "$ROOT"
require_bundle_id
resolve_team_id

if git submodule status --recursive | grep -q '^-'; then
  fail "some git submodules are not checked out (run tg-doctor)"
fi
required_xcode="$(jq -r .xcode versions.json)"
actual_xcode="$(xcodebuild -version | awk 'NR == 1 { print $2 }')"
if [ "$actual_xcode" != "$required_xcode" ] && [ "$OVERRIDE_XCODE" = 0 ]; then
  fail "Xcode $actual_xcode is selected, versions.json needs $required_xcode (or use --override-xcode)"
fi

# The highest build number of the IPAs in $OUT (Telegram-<version>-<build>.ipa), or 0.
newest_built_number() {
  find "$OUT" -maxdepth 1 -name 'Telegram-*-*.ipa' -type f 2>/dev/null |
    sed -E 's/.*-([0-9]+)\.ipa$/\1/' | sort -n | tail -n 1 | grep . || echo 0
}

# A build of uncommitted changes has the commit count of the last commit, so the
# number is also at least one more than the newest IPA: AltStore then sees an update.
if [ -z "$BUILD_NUMBER" ]; then
  from_git=$(($(git rev-list --count HEAD) + $(cat build_number_offset)))
  after_newest=$(($(newest_built_number) + 1))
  BUILD_NUMBER=$((from_git > after_newest ? from_git : after_newest))
fi
[[ "$BUILD_NUMBER" =~ ^[0-9]+$ ]] || fail "the build number must be a number: $BUILD_NUMBER"

API_ID="$(secret TG_API_ID TG_API_ID_REF)" || exit 1
API_HASH="$(secret TG_API_HASH TG_API_HASH_REF)" || exit 1
[[ "$API_ID" =~ ^[0-9]+$ ]] || fail "api_id must be a number"

STAGE="$WORK_ROOT/stage"
CODESIGNING="$STAGE/codesigning"
ARTIFACTS="$STAGE/artifacts"
CONFIG="$STAGE/configuration.json"
# .bazelrc imports this file only while it exists (try-import).
BAZELRC="$WORK_ROOT/build.bazelrc"
rm -rf "$STAGE"
mkdir -p "$CODESIGNING/profiles" "$CODESIGNING/certs" "$ARTIFACTS" "$OUT"
cleanup() { rm -f "$BAZELRC" "$CONFIG"; }
trap cleanup EXIT

log "Bundle ID $BUNDLE_ID, Team ID $TEAM_ID, build $BUILD_NUMBER, $CONFIGURATION"

# --- 1. Build configuration ---------------------------------------------------
# Not an App Store build: no App Store receipt, no in-app purchase. Siri and iCloud
# are off, because their entitlements need App ID capabilities that AltStore does
# not set up.
(
  umask 077
  jq --arg bundle_id "$BUNDLE_ID" --arg team_id "$TEAM_ID" \
    --arg api_id "$API_ID" --arg api_hash "$API_HASH" '
    . + {
      bundle_id: $bundle_id,
      api_id: $api_id,
      api_hash: $api_hash,
      team_id: $team_id,
      is_internal_build: "false",
      is_appstore_build: "false",
      appstore_id: "0",
      premium_iap_product_id: "",
      enable_siri: false,
      enable_icloud: false
    }' build-system/appstore-configuration.json >"$CONFIG"
)
unset API_HASH

# --- 2. Provisioning profiles -------------------------------------------------
# Make.py copies the profiles whose application-identifier starts with
# <team>.<bundle ID>. rules_apple compares the app's entitlements with them, and
# refuses an expired one. A profile is a CMS-signed plist; neither tool checks the
# signer, so a throwaway key signs these.
make_profiles() {
  local signer="$STAGE/profile-signer" source name plist expires now
  mkdir -p "$signer"
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=tg-build profile signer" \
    -keyout "$signer/key.pem" -out "$signer/cert.pem" 2>/dev/null ||
    fail "openssl cannot make the profile signing key"
  now="$(/bin/date -u +%Y-%m-%dT%H:%M:%SZ)"
  expires="$(/bin/date -u -v+10y +%Y-%m-%dT%H:%M:%SZ)"
  for source in build-system/fake-codesigning/profiles/*.mobileprovision; do
    name="$(basename "$source" .mobileprovision)"
    # The watch app is not in this build.
    case "$name" in WatchApp | WatchExtension) continue ;; esac
    plist="$signer/$name.plist"
    openssl smime -inform der -verify -noverify -in "$source" 2>/dev/null |
      sed -e "s/C67CF9S4VU/$TEAM_ID/g" -e "s/ph\.telegra\.Telegraph/$BUNDLE_ID/g" >"$plist"
    /usr/bin/plutil -replace ExpirationDate -date "$expires" "$plist"
    /usr/bin/plutil -replace CreationDate -date "$now" "$plist"
    /usr/bin/plutil -replace UUID -string "$(uuidgen)" "$plist"
    /usr/bin/plutil -replace Name -string "tg-build $name" "$plist"
    # The extensions take their entitlements from these profiles. The templates are
    # App Store profiles of the official app: beta-reports-active is for TestFlight,
    # and usernotifications.filtering needs Apple's approval for each app.
    for key in beta-reports-active 'com\.apple\.developer\.usernotifications\.filtering'; do
      /usr/bin/plutil -remove "Entitlements.$key" "$plist" 2>/dev/null || true
    done
    openssl cms -sign -nodetach -binary -outform DER -signer "$signer/cert.pem" \
      -inkey "$signer/key.pem" -in "$plist" -out "$CODESIGNING/profiles/$name.mobileprovision" ||
      fail "openssl cannot sign the $name profile"
  done
  rm -rf "$signer"
}
make_profiles

# --- 3. Build -----------------------------------------------------------------
# The identity "-" signs ad hoc, so the build needs no certificate in the keychain.
printf 'build --@build_bazel_rules_apple//apple/build_settings:signing_certificate_name=-\n' >"$BAZELRC"

# Bazel cannot start a persistent worker from a path with non-ASCII characters, and
# .bazelrc uses one for Swift. Without the worker, the same compiler runs per module.
if [[ "${BAZEL_USER_ROOT:-$HOME}" == *[![:ascii:]]* ]]; then
  log "The bazel root has non-ASCII characters: building Swift without the persistent worker"
  printf 'build:macos --strategy=SwiftCompile=standalone\n' >>"$BAZELRC"
fi

require_parent_dir "$BAZEL_CACHE" TG_BAZEL_CACHE
make_args=(--cacheDir "$BAZEL_CACHE")
if [ -n "$BAZEL_USER_ROOT" ]; then
  require_parent_dir "$BAZEL_USER_ROOT" TG_BAZEL_USER_ROOT
  make_args+=(--bazelUserRoot "$BAZEL_USER_ROOT")
fi
[ "$OVERRIDE_XCODE" = 0 ] || make_args+=(--overrideXcodeVersion)
make_args+=(build)
[ "$CONTINUE_ON_ERROR" = 0 ] || make_args+=(--continueOnError)
make_args+=(
  --configurationPath "$CONFIG"
  --codesigningInformationPath "$CODESIGNING"
  --configuration "$CONFIGURATION"
  --buildNumber "$BUILD_NUMBER"
  --outputBuildArtifactsPath "$ARTIFACTS"
)

log "Running Make.py (the first build takes a long time)"
# Make.py and bazel get the macOS tools only: the nix shell puts GNU tools first in
# PATH, and the build scripts expect the macOS ones. Only Make.py itself runs on
# the nix python3.
# DEVELOPER_DIR is in the key of bazel's saved Xcode data, so an Xcode update refreshes it.
env PATH=/usr/bin:/bin:/usr/sbin:/sbin DEVELOPER_DIR="$(env -u DEVELOPER_DIR /usr/bin/xcode-select -p)" \
  "$(command -v python3)" -u build-system/Make/Make.py "${make_args[@]}"

# --- 4. Result ----------------------------------------------------------------
IPA="$ARTIFACTS/Telegram.ipa"
[ -f "$IPA" ] || fail "Make.py made no IPA at $IPA"
CHECK="$STAGE/check"
unzip -q "$IPA" 'Payload/*.app/Info.plist' -d "$CHECK"
INFO="$(find "$CHECK/Payload" -maxdepth 2 -name Info.plist -print -quit)"
executable="$(dirname "$INFO" | sed "s|^$CHECK/||")/$(plist_get "$INFO" CFBundleExecutable)"
unzip -q "$IPA" "$executable" -d "$CHECK"
check_app_entitlements "$CHECK/$executable"
built_bundle_id="$(plist_get "$INFO" CFBundleIdentifier)"
version="$(plist_get "$INFO" CFBundleShortVersionString)"
build="$(plist_get "$INFO" CFBundleVersion)"
[ "$built_bundle_id" = "$BUNDLE_ID" ] || fail "the IPA has bundle ID $built_bundle_id, not $BUNDLE_ID"
NAME="Telegram-$version-$build.ipa"
cp "$IPA" "$OUT/$NAME"
rm -rf "$CHECK"
log "IPA: $OUT/$NAME"
log "The App ID $BUNDLE_ID.$TEAM_ID needs these capabilities: $(required_capabilities | paste -sd , - | sed 's/,/, /g')"
log "Next: tg-publish"
