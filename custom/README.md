# Custom build for AltStore

These tools build this fork of Telegram for iOS and publish it to an AltStore Classic source.
This is not an official Telegram app. Telegram asks for these rules in `README.md`: use your own
`api_id`, and do not show the build as the official app.

## Files

| File | Purpose |
| --- | --- |
| `custom/flake.nix` | The commands and their tools. `.envrc` loads it with direnv. |
| `custom/scripts/` | The text of the commands. `common.sh` comes before each command. |
| `custom/config.env` | Shared settings. |
| `custom/local.env` | Your settings (bundle ID, 1Password references, server URLs). Git ignores it. Example: `local.env.example`. |
| `.envrc` | Loads the flake and the two settings files. |
| `.bazelrc` (last line) | Imports `build-input/custom/build.bazelrc`. Only `tg-build` writes that file, and only during its build. |

The flake is in `custom/`, and `.envrc` loads it as `path:./custom`. Thus Nix copies only
`custom/` to the store. A flake at the root of the repository makes Nix copy the full
repository (many GB) to the store.

## Commands

All commands have `--help`.

- `tg-doctor`: does a check of the things that the other commands need. It changes nothing.
- `tg-build`: builds the IPA into `build-input/custom/out/`.
- `tg-publish`: publishes the newest IPA to the AltStore source. `--dry-run` writes the files but does not upload them.
- `tg-release`: runs `tg-doctor`, `tg-build` and `tg-publish`.

## How the build is signed

The build signs the app ad hoc (no certificate). AltStore signs the app again with your
Apple account when it installs the app, so the IPA needs no real signature.

The build still needs provisioning profiles for your bundle ID:

1. Make.py uses only the profiles whose `application-identifier` starts with `<Team ID>.<bundle ID>`.
2. rules_apple compares the entitlements of the app with the profile, and it stops on an expired profile.

`tg-build` makes these profiles from `build-system/fake-codesigning/profiles`. It changes the
Team ID and the bundle ID, sets a new expiry date, and signs them with a throwaway key. They
are not real Apple profiles. The ad hoc build does not put them in the app.

## First setup

1. Install the Xcode version that `versions.json` names (key `xcode`), for example with
   Xcodes.app. Then select it: `sudo xcode-select -s /Applications/Xcode-<version>.app`.
2. Get an `api_id` and `api_hash` at <https://my.telegram.org/apps>. Put them in 1Password, at
   the references in `custom/local.env` (or set `TG_API_ID` and `TG_API_HASH` there).
3. Make sure that the disk has more than 80 GB free.
4. In the repository: `direnv allow`, then `tg-doctor`. Fix each line that shows `FIX`.
5. `tg-release`. The first build takes a long time (more than one hour is possible).
6. In AltStore on the device: Sources, +, then the `source.json` URL that `tg-publish` shows.
   Then install the app from that source.
7. Turn on the App ID capabilities (next section). Then do the steps of "Push notifications".

## App ID capabilities

AltStore makes the App ID `<bundle ID>.<Team ID>` (for example `ovh.ulz.telegram.3Z25DT3NGV`)
when it installs the app for the first time. When AltStore signs the app, it removes each
entitlement whose capability is not on the App ID. Thus you must turn on these capabilities by
hand, one time:

1. Go to <https://developer.apple.com/account/resources/identifiers/list> and sign in with the
   Apple account that AltStore uses.
2. Open the App ID `<bundle ID>.<Team ID>`. If it is not in the list, install the app with
   AltStore first.
3. In Capabilities, select these items:
   - **Push Notifications**: notifications. Do not set up its certificates here (see
     "Push notifications").
   - **Communication Notifications**: the avatar of the sender or of the group in a
     notification. Without it, a notification shows the app icon.
   - **App Groups**: AltStore turns it on. Do not change it.
4. Click Save. If Apple asks you to confirm the change, click Confirm.
5. On the device, in AltStore, My Apps: refresh the app (or install the new version). AltStore
   then gets a provisioning profile with the new capabilities.

The commands check what they can. Apple's servers keep the App ID, and the commands cannot read
it:

- `tg-build` and `tg-publish` stop when the app does not have the entitlements of these
  capabilities. The list is `REQUIRED_ENTITLEMENTS` in `custom/scripts/common.sh`.
- `tg-doctor` checks the newest IPA, and shows the capabilities that the App ID must have.
- No command can check the App ID or the installed app. If a feature of the list above does not
  work on the device, look at the App ID first.

## Update

1. `tg-release`. AltStore shows a higher build number as an update.

`tg-build` sets the build number. It is the commit count plus `build_number_offset`, as in
upstream CI, but at least one more than the newest IPA in `build-input/custom/out/`. Thus a
build of uncommitted changes also gets a new number. `--build-number` sets a different number.

## Push notifications

Telegram's servers send the pushes of your `api_id` with the APNs certificate that you upload
in the Telegram developer center. The content is encrypted with a key of your account, so the
certificate carries only encrypted data.

AltStore adds `.<Team ID>` to the bundle ID (`ovh.ulz.telegram` becomes
`ovh.ulz.telegram.3Z25DT3NGV`). The certificate must be for that final ID.

AltStore signs with a development profile, so iOS gives the app sandbox push tokens. The app
reads `aps-environment` from its embedded profile and tells Telegram to use the sandbox
gateway (`apsUsesSandboxEnvironment` in `submodules/TelegramUI/Sources/SharedAccountContext.swift`).

Setup, after the first install with AltStore:

1. Make sure that the App ID has its capabilities (see "App ID capabilities").
2. Certificates, +: "Apple Push Notification service SSL (Sandbox & Production)", for that App ID.
   Make the certificate signing request in Keychain Access (Certificate Assistant).
3. Open the `.cer` file (Keychain Access imports it). Export the certificate and its key as `.p12`.
4. Upload it in the Telegram developer center as the APNS production certificate.
5. Open the app, so that it registers its tokens again. Then send yourself a message from
   another device, with the app in the background.

Not verified yet:

- that Telegram sends to the sandbox gateway with this certificate when the app asks for it;
- that incoming calls ring: they use VoIP pushes (topic `<bundle ID>.voip`). This command shows
  the topics of the certificate: `openssl x509 -inform der -in aps.cer -noout -text`.

The certificate expires after about one year. Set its date in `custom/local.env`
(`TG_APNS_CERT_EXPIRES`, YYYY-MM-DD). This command shows it:
`openssl x509 -inform der -in aps.cer -noout -enddate`. From 30 days before that date, `.envrc`
shows a warning each time you enter the folder. Make a new certificate, upload it to Telegram,
and set the new date.

## Entitlements

`Telegram/BUILD` gives the app its entitlements. Some of them depend on a setting
(`enable_siri`, `enable_icloud` in the configuration that `tg-build` writes) or on the bundle ID.
For each capability that the app uses, the App ID must have it (see "App ID capabilities").
If you turn on one more entitlement, add it to `REQUIRED_ENTITLEMENTS` in
`custom/scripts/common.sh`, and turn on its capability on the App ID.

On in this build:

| Entitlement | Feature | App ID capability |
| --- | --- | --- |
| `aps-environment` | Push notifications | Push Notifications |
| `com.apple.security.application-groups` | Data shared with the extensions | App Groups (AltStore turns it on) |
| `com.apple.developer.usernotifications.communication` | Avatar of the sender or of the group in notifications | Communication Notifications |

Off, and you can turn them on:

| Entitlement | Feature | How to turn it on |
| --- | --- | --- |
| `com.apple.developer.siri` | Send messages with Siri (Intents extension), and Siri permission in the app | Set `enable_siri: true` in `tg-build.sh`, and turn on Siri on the App ID. Not tested with AltStore. |
| `com.apple.developer.background-tasks.continued-processing.gpu` | GPU use in the background tasks that upload media and stories (`SharedWakeupManager`). The background tasks work without it. | Remove the `ph.telegra.Telegraph` condition in `Telegram/BUILD`, and add the capability (Background GPU Access) to the App ID. Not tested: possibly Apple must approve it. |

Off, and they do not help this build:

| Entitlement | Why not |
| --- | --- |
| `com.apple.developer.icloud-*` (`enable_icloud`) | The app reads backup server addresses from the CloudKit container (`CloudData`). Telegram fills the container of the official app only. A container of your App ID is empty. |
| `com.apple.developer.associated-domains` | `t.me` and `telegram.org` give their links to the Team ID of the official app only. |
| `com.apple.developer.in-app-payments` | The Apple Pay merchant IDs belong to Telegram. |
| `com.apple.developer.applesignin` | For the App Store app only. Telegram's servers would have to accept your bundle ID. Not tested. |
| `com.apple.developer.pushkit.unrestricted-voip` | Apple must approve it. Without it, calls use the usual VoIP push rules. |
| `com.apple.developer.carplay-messaging` | Apple must approve it (CarPlay). |
| `com.apple.developer.usernotifications.filtering` | Apple must approve it. `tg-build` removes it from the profiles. |

## Known limits

- **A bazel root with non-ASCII characters** (`TG_BAZEL_USER_ROOT`, for example on the volume
  `Almacén`). Bazel cannot start its persistent Swift worker there. `tg-build` finds this and
  builds Swift without that worker.
- **Siri and iCloud are off.** See "Entitlements".
- **The bundle ID is the identity of the app.** If you change `TG_BUNDLE_ID`, iOS sees a
  different app, and the data of the old one does not move.
- **The tgcalls submodule.** `.gitmodules` gives it as `../tgcalls.git`, relative to `origin`.
  This fork has no such repository. Use the upstream one in your local git configuration:
  `git config submodule.submodules/TgVoipWebrtc/tgcalls.url https://github.com/TelegramMessenger/tgcalls.git`.
