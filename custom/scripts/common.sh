# Shared by the tg-* commands. custom/flake.nix puts this text before each command.
# Settings come from the environment: custom/config.env and custom/local.env (.envrc loads them).

PROG="${0##*/}"
readonly PROG
readonly PLISTBUDDY=/usr/libexec/PlistBuddy

log() { printf '==> %s\n' "$*" >&2; }
warn() { printf 'warning: %s\n' "$*" >&2; }
fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

# .envrc sets TG_ROOT. Without direnv, the superproject of the current directory is the root.
if [ -z "${TG_ROOT:-}" ]; then
  TG_ROOT="$(git rev-parse --show-superproject-working-tree 2>/dev/null)"
  [ -n "$TG_ROOT" ] || TG_ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" ||
    fail "run $PROG inside the Telegram-iOS repository"
fi
readonly ROOT="$TG_ROOT"
[ -f "$ROOT/build-system/Make/Make.py" ] || fail "$ROOT is not the Telegram-iOS repository"

# build-input/ is in .gitignore. Make.py keeps its own files there too.
readonly WORK_ROOT="$ROOT/build-input/custom"
readonly OUT="$WORK_ROOT/out"

# Where bazel keeps its output (the largest part of a build) and its disk cache.
# An empty BAZEL_USER_ROOT keeps bazel 9 default, ~/Library/Caches/bazel/_bazel_$USER.
# Only tg-build and tg-doctor use them.
# shellcheck disable=SC2034
readonly BAZEL_CACHE="${TG_BAZEL_CACHE:-$HOME/telegram-bazel-cache}"
# shellcheck disable=SC2034
readonly BAZEL_USER_ROOT="${TG_BAZEL_USER_ROOT:-}"

# require_parent_dir <directory> <setting name>
# A directory on a volume that is not mounted would go into /Volumes on the system disk.
require_parent_dir() {
  [ -d "$(dirname "$1")" ] || fail "the parent directory of $2=$1 does not exist (is its volume mounted?)"
}

BUNDLE_ID="${TG_BUNDLE_ID:-}"
TEAM_ID="${TG_TEAM_ID:-}"
readonly SIGNING_IDENTITY="${TG_SIGNING_IDENTITY:-Apple Development}"

plist_get() { "$PLISTBUDDY" -c "Print :$2" "$1"; }

# Prints the top-level keys of a plist that match an extended regex. PlistBuddy
# indents top-level keys with exactly four spaces.
plist_keys() { "$PLISTBUDDY" -c Print "$1" 2>/dev/null | sed -nE "s/^    ($2) = .*/\1/p"; }

# The Team ID is the organizational unit of your Apple Development certificate.
resolve_team_id() {
  if [ -z "$TEAM_ID" ]; then
    TEAM_ID="$(/usr/bin/security find-certificate -c "$SIGNING_IDENTITY" -p 2>/dev/null |
      /usr/bin/openssl x509 -noout -subject -nameopt multiline 2>/dev/null |
      awk -F' = ' '/organizationalUnitName/ { print $2; exit }')"
  fi
  [[ "$TEAM_ID" =~ ^[[:alnum:]]{10}$ ]] ||
    fail "no Team ID found for the certificate \"$SIGNING_IDENTITY\"; set TG_TEAM_ID in custom/local.env"
}

require_bundle_id() {
  [[ "$BUNDLE_ID" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] ||
    fail "TG_BUNDLE_ID is not set or not valid (\"$BUNDLE_ID\"); set it in custom/local.env"
}

# secret <value variable name> <1Password reference variable name>
# Prints the value of the first variable, or else reads the 1Password reference.
secret() {
  local value="${!1:-}" reference="${!2:-}"
  if [ -n "$value" ]; then
    printf '%s' "$value"
  elif [ -n "$reference" ]; then
    command -v op >/dev/null || fail "the 1Password CLI (op) is necessary to read $2=$reference"
    op read --no-newline "$reference" || fail "cannot read $reference ($2)"
  else
    fail "set $1 or $2 in custom/local.env"
  fi
}

# The newest IPA that tg-build made.
latest_ipa() {
  local ipa
  ipa="$(find "$OUT" -maxdepth 1 -name '*.ipa' -type f -print0 2>/dev/null |
    xargs -0 ls -t 2>/dev/null | head -n 1)"
  [ -n "$ipa" ] || fail "no IPA in $OUT; run tg-build first"
  printf '%s' "$ipa"
}

# The entitlements that the main app of this build must have, each with the App ID
# capability that keeps it when AltStore signs the app again ("<entitlement>|<capability>").
# AltStore removes an entitlement whose capability is not on the App ID. Nothing on
# this Mac can see the App ID, so turn on each capability by hand: custom/README.md,
# "App ID capabilities".
readonly REQUIRED_ENTITLEMENTS=(
  "aps-environment|Push Notifications"
  "com.apple.security.application-groups|App Groups"
  "com.apple.developer.usernotifications.communication|Communication Notifications"
)

# check_app_entitlements <app bundle or its executable>
# Fails when the signature of the app does not have all REQUIRED_ENTITLEMENTS.
check_app_entitlements() {
  local plist missing="" pair key
  plist="$(mktemp)"
  /usr/bin/codesign -d --entitlements - --xml "$1" >"$plist" 2>/dev/null ||
    { rm -f "$plist"; fail "cannot read the entitlements of $1"; }
  for pair in "${REQUIRED_ENTITLEMENTS[@]}"; do
    key="${pair%%|*}"
    "$PLISTBUDDY" -c "Print :$key" "$plist" >/dev/null 2>&1 || missing="$missing $key"
  done
  rm -f "$plist"
  [ -z "$missing" ] || fail "the app does not have these entitlements:$missing (see Telegram/BUILD)"
}

# Prints the App ID capabilities that REQUIRED_ENTITLEMENTS need, one per line.
required_capabilities() {
  local pair
  for pair in "${REQUIRED_ENTITLEMENTS[@]}"; do printf '%s\n' "${pair#*|}"; done
}
