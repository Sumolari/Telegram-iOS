readonly CODESIGN=/usr/bin/codesign
IPA=""
KEEP="${TG_ALTSTORE_KEEP:-1}"
DRY_RUN=0

usage() {
  cat <<EOF
Usage: $PROG [options] [ipa]

Publishes an IPA from tg-build to your AltStore Classic source. With no ipa, it
publishes the newest IPA in $OUT.

The source server (altstore-source) reads these files, one directory per app:
  apps/<bundle ID>/app.json            app keys
  apps/<bundle ID>/<version>-<build>.json  version keys
  apps/<bundle ID>/<version>-<build>.ipa   the IPA
and adds bundleIdentifier, versions, downloadURL and size to source.json.

Options:
  --keep <n>     Keep the <n> newest versions on the server. Default: $KEEP.
  --dry-run      Write the files in $WORK_ROOT/publish but do not upload them.
  -h, --help     Show this help.

Settings (custom/local.env): TG_ALTSTORE_PUBLISH_URL, TG_ALTSTORE_SOURCE_URL,
TG_ALTSTORE_TOKEN or TG_ALTSTORE_TOKEN_REF, TG_APP_NAME, TG_DEVELOPER_NAME, TG_ICON.
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --keep) KEEP="${2:?--keep needs a value}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h | --help) usage; exit 0 ;;
    -*) fail "unknown option: $1 (see $PROG --help)" ;;
    *) IPA="$1"; shift ;;
  esac
done
[[ "$KEEP" =~ ^[1-9][0-9]*$ ]] || fail "--keep needs a number of 1 or more"

cd "$ROOT"
[ -n "$IPA" ] || IPA="$(latest_ipa)"
[ -f "$IPA" ] || fail "no IPA at $IPA"
PUBLISH_URL="${TG_ALTSTORE_PUBLISH_URL:-}"
SOURCE_URL="${TG_ALTSTORE_SOURCE_URL:-}"
[ -n "$PUBLISH_URL" ] && [ -n "$SOURCE_URL" ] ||
  fail "set TG_ALTSTORE_PUBLISH_URL and TG_ALTSTORE_SOURCE_URL in custom/local.env"
ICON="${TG_ICON:-$ROOT/Telegram/Telegram-iOS/DefaultAppIcon.xcassets/AppIconLLC.appiconset/Simple-iTunesArtwork.png}"
[ -f "$ICON" ] || fail "no icon at $ICON (TG_ICON)"

WORK="$WORK_ROOT/publish"
rm -rf "$WORK"
mkdir -p "$WORK/unpacked"
unzip -q "$IPA" -d "$WORK/unpacked"
APP="$(find "$WORK/unpacked/Payload" -mindepth 1 -maxdepth 1 -name '*.app' -type d -print -quit)"
[ -n "$APP" ] || fail "no Payload/*.app in $IPA"

check_app_entitlements "$APP"
BUNDLE_ID="$(plist_get "$APP/Info.plist" CFBundleIdentifier)"
VERSION="$(plist_get "$APP/Info.plist" CFBundleShortVersionString)"
BUILD="$(plist_get "$APP/Info.plist" CFBundleVersion)"
MIN_OS="$(plist_get "$APP/Info.plist" MinimumOSVersion 2>/dev/null || true)"
BASE="$VERSION-$BUILD"
log "$BUNDLE_ID $VERSION ($BUILD) from $IPA"

# AltStore refuses to install an app whose entitlements and privacy keys are not
# all in appPermissions, so they come from the signed bundles. The format does not
# need application-identifier and com.apple.developer.team-identifier.
# https://faq.altstore.io/developers/make-a-source
entitlements="[]"
privacy="{}"
while IFS= read -r -d '' bundle; do
  "$CODESIGN" -d --entitlements - --xml "$bundle" >"$WORK/entitlements.plist" 2>/dev/null || true
  while IFS= read -r key; do
    entitlements="$(jq -c --arg key "$key" '. + [$key] | unique' <<<"$entitlements")"
  done < <(plist_keys "$WORK/entitlements.plist" '[^ ]+' |
    grep -vxE 'application-identifier|com\.apple\.developer\.team-identifier' || true)
  while IFS= read -r key; do
    privacy="$(jq -c --arg key "$key" --arg value "$(plist_get "$bundle/Info.plist" "$key")" \
      '. + {($key): $value}' <<<"$privacy")"
  done < <(plist_keys "$bundle/Info.plist" '[A-Za-z]+UsageDescription' || true)
done < <(find "$APP" -maxdepth 3 \( -path "$APP" -o -name '*.appex' \) -type d -print0)

COMMIT="$(git rev-parse --short HEAD)"
APP_NAME="${TG_APP_NAME:-Telegram}"
jq -n \
  --arg name "$APP_NAME" \
  --arg developer "${TG_DEVELOPER_NAME:-$(/usr/bin/id -F 2>/dev/null || /usr/bin/id -un)}" \
  --arg version "$VERSION" \
  --arg icon_url "${SOURCE_URL%/}/apps/$BUNDLE_ID/icon.png" \
  --arg header_url "${SOURCE_URL%/}/apps/$BUNDLE_ID/header.png" \
  --argjson entitlements "$entitlements" \
  --argjson privacy "$privacy" '
  {
    name: $name,
    subtitle: "Unofficial build of Telegram for iOS",
    developerName: $developer,
    localizedDescription: "Telegram for iOS \($version), built from source. Not an official Telegram app.",
    iconURL: $icon_url,
    headerURL: $header_url,
    tintColor: "#2AABEE",
    category: "social",
    appPermissions: { entitlements: $entitlements, privacy: $privacy }
  }' >"$WORK/app.json"

jq -n \
  --arg version "$VERSION" \
  --arg build "$BUILD" \
  --arg min_os "$MIN_OS" \
  --arg commit "$COMMIT" \
  --arg subject "$(git log -1 --format=%s)" \
  --arg date "$(/bin/date -u +%Y-%m-%dT%H:%M:%SZ)" '
  {
    version: $version,
    buildVersion: $build,
    marketingVersion: "\($version) (\($build))",
    date: $date,
    localizedDescription: "Commit \($commit): \($subject)"
  } + (if $min_os == "" then {} else { minOSVersion: $min_os } end)' >"$WORK/$BASE.json"

# The header is 3:2, the aspect ratio that AltStore recommends: the icon on the
# color of its corner.
magick "$ICON" -resize 1024x1024 "$WORK/icon.png"
magick "$WORK/icon.png" -resize 900x900 \
  -background "$(magick "$WORK/icon.png" -format '%[pixel:p{0,0}]' info:)" \
  -gravity center -extent 1500x1000 "$WORK/header.png"
cp "$IPA" "$WORK/$BASE.ipa"

log "Entitlements: $(jq -r 'join(", ")' <<<"$entitlements")"
if [ "$DRY_RUN" = 1 ]; then
  log "Dry run: the files are in $WORK"
  exit 0
fi

# The token goes to curl in a header file, so that it is not in the process list.
token="$(secret TG_ALTSTORE_TOKEN TG_ALTSTORE_TOKEN_REF)" || exit 1
(umask 077 && printf 'Authorization: Bearer %s\n' "$token" >"$WORK/publish-headers")
unset token
trap 'rm -f "$WORK/publish-headers"' EXIT

# publish_request <method> <path under the publish URL> [curl arguments...]
publish_request() {
  local method="$1" path="$2"
  shift 2
  curl -fsS -X "$method" -H @"$WORK/publish-headers" "$@" "${PUBLISH_URL%/}/$path"
}

# The server lists a version when both its .json and its .ipa are there, so the
# version keys go last.
log "Uploading to $PUBLISH_URL"
for file in icon.png header.png app.json "$BASE.ipa" "$BASE.json"; do
  publish_request PUT "apps/$BUNDLE_ID/$file" --upload-file "$WORK/$file" -o /dev/null ||
    fail "cannot upload $file to $PUBLISH_URL"
done

# Remove all but the $KEEP newest versions: the highest build numbers. The server
# lists the files as JSON (nginx autoindex).
while IFS= read -r name; do
  publish_request DELETE "apps/$BUNDLE_ID/$name" -o /dev/null || warn "cannot delete $name"
done < <(publish_request GET "apps/$BUNDLE_ID/" | jq -r --argjson keep "$KEEP" '
  [.[] | select(.type == "file") | .name | select(test("^.+-[0-9]+\\.(json|ipa)$"))
   | sub("\\.(json|ipa)$"; "")] | unique
  | sort_by(split("-") | last | tonumber) | reverse
  | .[$keep:][] | (. + ".json", . + ".ipa")')

rm -f "$WORK/$BASE.ipa"
log "Published $VERSION ($BUILD): ${SOURCE_URL%/}/source.json"
log "Before you install it, make sure that the App ID has: $(required_capabilities | paste -sd , - | sed 's/,/, /g') (custom/README.md, \"App ID capabilities\")"
log "In AltStore: Sources > + > ${SOURCE_URL%/}/source.json (only once)"
