usage() {
  cat <<EOF
Usage: $PROG

Does a check of the things that tg-build and tg-publish need. It changes nothing.
EOF
}
case "${1:-}" in
  -h | --help) usage; exit 0 ;;
  "") ;;
  *) fail "unknown option: $1 (see $PROG --help)" ;;
esac

PROBLEMS=0
ok() { printf '  ok    %s\n' "$*"; }
bad() {
  printf '  FIX   %s\n' "$*"
  PROBLEMS=$((PROBLEMS + 1))
}
note() { printf '  note  %s\n' "$*"; }

cd "$ROOT"
echo "Telegram-iOS at $ROOT"

required_xcode="$(jq -r .xcode versions.json)"
actual_xcode="$(xcodebuild -version 2>/dev/null | awk 'NR == 1 { print $2 }')"
if [ "$actual_xcode" = "$required_xcode" ]; then
  if xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
    ok "Xcode $actual_xcode ($(xcode-select -p))"
  else
    bad "Xcode $actual_xcode needs its first-launch setup: sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch"
  fi
else
  installed_xcode="$(find /Applications -maxdepth 1 -name "Xcode*$required_xcode*.app" -print -quit)"
  if [ -n "$installed_xcode" ]; then
    bad "Xcode ${actual_xcode:-none} is selected, versions.json needs $required_xcode. Select it: sudo xcode-select -s $installed_xcode"
  else
    bad "Xcode ${actual_xcode:-none} is selected, versions.json needs $required_xcode. Install it (Xcodes.app), then select it with sudo xcode-select -s"
  fi
fi

# Since Xcode 26 the Metal shader compiler is a separate download.
if xcrun metal --version 2>&1 | grep -q '^Apple metal version'; then
  ok "Metal toolchain"
else
  bad "the Metal toolchain is not installed: xcodebuild -downloadComponent MetalToolchain"
fi

missing_submodules="$(git submodule status --recursive | grep -c '^-' || true)"
if [ "$missing_submodules" = 0 ]; then
  ok "git submodules are checked out"
else
  bad "$missing_submodules git submodules are not checked out: git submodule update --init --recursive --jobs 8"
fi
tgcalls_url="$(git config --get submodule.submodules/TgVoipWebrtc/tgcalls.url || true)"
case "$tgcalls_url" in
  *TelegramMessenger/tgcalls*) ok "tgcalls comes from $tgcalls_url" ;;
  *) note "tgcalls URL is \"$tgcalls_url\"; your fork has no tgcalls repository. Use: git config submodule.submodules/TgVoipWebrtc/tgcalls.url https://github.com/TelegramMessenger/tgcalls.git" ;;
esac

# The 80 GB is an estimate for the bazel output and cache, not a measurement.
output_dir="${BAZEL_USER_ROOT:-$HOME/Library/Caches/bazel}"
for pair in "TG_BAZEL_USER_ROOT:$output_dir" "TG_BAZEL_CACHE:$BAZEL_CACHE"; do
  name="${pair%%:*}" dir="${pair#*:}"
  if [ ! -d "$(dirname "$dir")" ]; then
    bad "$name=$dir: its parent directory does not exist (is its volume mounted?)"
    continue
  fi
  free_gb="$(/bin/df -g "$(dirname "$dir")" | awk 'NR == 2 { print $4 }')"
  if [ "$free_gb" -ge 80 ]; then
    ok "$free_gb GB free for $dir"
  else
    bad "only $free_gb GB free for $dir; a first build can use more than 80 GB. Set $name in custom/local.env to a directory on a larger volume"
  fi
done
case "$output_dir$BAZEL_CACHE" in
  *[![:ascii:]]*) note "a non-ASCII character in a bazel path can break the build" ;;
esac

if [ -n "$BUNDLE_ID" ]; then ok "bundle ID $BUNDLE_ID"; else bad "set TG_BUNDLE_ID in custom/local.env"; fi

team=""
if team="$(resolve_team_id 2>/dev/null && echo "$TEAM_ID")"; then
  ok "Team ID $team"
else
  bad "no Team ID: set TG_TEAM_ID, or install an \"$SIGNING_IDENTITY\" certificate"
fi

for pair in TG_API_ID:TG_API_ID_REF TG_API_HASH:TG_API_HASH_REF TG_ALTSTORE_TOKEN:TG_ALTSTORE_TOKEN_REF; do
  name="${pair%%:*}" reference="${pair#*:}"
  if [ -n "${!name:-}" ]; then
    ok "$name is set"
  elif [ -n "${!reference:-}" ]; then
    if command -v op >/dev/null && op read --no-newline "${!reference}" >/dev/null 2>&1; then
      ok "$reference can be read"
    else
      bad "cannot read $reference=${!reference} (1Password item missing, or op is not signed in)"
    fi
  else
    bad "set $name or $reference in custom/local.env"
  fi
done

if [ -n "${TG_ALTSTORE_PUBLISH_URL:-}" ] && [ -n "${TG_ALTSTORE_SOURCE_URL:-}" ]; then
  ok "AltStore source ${TG_ALTSTORE_SOURCE_URL%/}/source.json"
else
  bad "set TG_ALTSTORE_PUBLISH_URL and TG_ALTSTORE_SOURCE_URL in custom/local.env"
fi

# The newest IPA must have the entitlements. The App ID is on Apple's servers, so
# only a note can name its capabilities.
if ipa="$(latest_ipa 2>/dev/null)"; then
  check_dir="$(mktemp -d)"
  executable="$(unzip -Z1 "$ipa" 'Payload/*.app/Info.plist' 2>/dev/null | head -n 1)"
  if [ -n "$executable" ] && unzip -q "$ipa" "$executable" -d "$check_dir" 2>/dev/null; then
    executable="$(dirname "$executable")/$(plist_get "$check_dir/$executable" CFBundleExecutable)"
    unzip -q "$ipa" "$executable" -d "$check_dir" 2>/dev/null || true
  fi
  if (check_app_entitlements "$check_dir/$executable") 2>/dev/null; then
    ok "$(basename "$ipa") has the entitlements of the App ID capabilities"
  else
    bad "$(basename "$ipa") does not have all the entitlements: build again with tg-build"
  fi
  rm -rf "$check_dir"
else
  note "no IPA yet: tg-build does a check of its entitlements"
fi
note "the App ID ${BUNDLE_ID:-<bundle ID>}.${team:-<Team ID>} must have: $(required_capabilities | paste -sd , - | sed 's/,/, /g') (custom/README.md, \"App ID capabilities\")"

if [ "$PROBLEMS" = 0 ]; then
  echo "Ready: run tg-build, then tg-publish (or tg-release for both)."
else
  echo "$PROBLEMS problem(s) to fix."
  exit 1
fi
