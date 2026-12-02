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

## Update

1. Commit your changes. The build number is the commit count plus `build_number_offset`,
   as in upstream CI. AltStore shows a higher build number as an update.
2. `tg-release`.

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

1. At developer.apple.com, Identifiers: open the App ID `<bundle ID>.<Team ID>`. Make sure
   that Push Notifications is on. If you change it, refresh the app in AltStore, so that
   AltStore gets a profile with push.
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

## Known limits

- **Siri and iCloud are off.** Their entitlements need App ID capabilities that AltStore does
  not set up.
- **The bundle ID is the identity of the app.** If you change `TG_BUNDLE_ID`, iOS sees a
  different app, and the data of the old one does not move.
- **The tgcalls submodule.** `.gitmodules` gives it as `../tgcalls.git`, relative to `origin`.
  This fork has no such repository. Use the upstream one in your local git configuration:
  `git config submodule.submodules/TgVoipWebrtc/tgcalls.url https://github.com/TelegramMessenger/tgcalls.git`.
