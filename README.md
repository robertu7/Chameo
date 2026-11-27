<p align="center">
  <img src="Assets/AppIconSource.png" alt="Chameo app icon" width="128">
</p>

# Chameo

Chameo is a macOS menu bar app for taking quick daily selfies and storing the photos in a dedicated Photos.app album. The name leans into the idea of seeing how your face, mood, style, and life change over time.

The app is intentionally small: click the camera icon in the menu bar, take a photo, preview it, then save it or retake it.

## Features

- Menu bar completion indicator with a compact popover UI. It opens Camera while
  today's Chameo is pending and today's Library entry after capture.
- Camera tab with mirrored live preview, optional live framing guidance, and an
  opt-in silent hands-free countdown.
- Capture preview flow:
  - `Take Chameo` captures into memory only.
  - `Save to Photos` writes the image to Photos.app.
  - `Retake` discards the in-memory preview without touching Photos.
  - Return performs the primary action; Escape retakes from preview.
- Optional automatic face alignment produces consistent square photos and falls back to the original when alignment is unavailable.
- Calendar-first Library showing captured, pending, missed, future, and
  pre-tracking days.
- Hover, keyboard focus, and selection preview a day's thumbnails, local
  date/time, and location name when available.
- Library exports Chameo photos in chronological order as a square H.264 MP4.
  Choose All Photos, a month, or a year, and 5,
  10, or 15 photos/sec. All Photos and 10 photos/sec are the defaults; the setup
  shows the selected photo count and video duration. Exports retain progress,
  iCloud download status, cancellation, and explicit Open Folder/Open Video
  actions when complete.
- Dedicated Photos.app album name configurable in Settings. If Photos already has an album with the same name, Chameo uses that album instead of creating another one. If the album is deleted externally, the next save recreates it.
- Optional location metadata on saved photos, off by default.
- Reminder scheduling with none, daily, and weekly repeat modes.
- Clicking a reminder notification opens the app directly to the Camera tab.
- Permission-denied states include direct System Settings recovery actions.
- Library deletion removes the original photo from Photos.
- Optional launch-at-login support.
- Daily user-approved update checks through Sparkle, with a manual check in
  General Settings.
- Native Liquid Glass controls on macOS 26+, with Reduce Transparency, Increase Contrast, and Reduce Motion support.
- Dedicated Settings window with General, Capture, Reminders, and Photos categories (⌘,).
- Menu-bar-only app with no Dock icon.

## Local Photo Copies

**Keep Local Copies** defaults to on for new Mac installations and off for new iPhone installations.
Chameo uses the fixed `~/Pictures/Chameo` folder; the test app uses
`~/Pictures/Chameo (test)` and has separate preferences. Settings → Photos shows
the location and offers **Open Folder**. The folder is created when needed.

Chameo saves full-resolution copies of new captures and retains older originals
when a timelapse export needs them. Exports use matching local originals first;
photos edited in Photos use their current Photos version. This does not copy the
entire library automatically. There is no separate resized-image cache.

Upgrading from a version with a custom destination directs future writes to the
fixed folder and leaves earlier copies in place, available to exports. A saved
off setting is preserved. Turning the option off or deleting a photo from Photos
or iCloud leaves the local files intact. Deleting a local file in Finder does not
delete the Photos/iCloud asset, and exports do not recreate removed or renamed
copies. Choose **Save Local Copy** from a photo's **Photo Actions** menu to restore
a missing copy while Keep Local Copies is on.

Chameo's inline deletion confirmation explains that Photos deletion also affects
synced devices when iCloud Photos is on. **Also Move the Local Copy to Trash** is
unchecked by default. If selected, Chameo moves its intact indexed copy to Trash
after Photos deletion succeeds. Changed local files are preserved, and a local
Trash failure shows a warning without undoing the Photos deletion.

Local folder failures show a warning without undoing a successful Photos
save or timelapse export. Offline export requires the selected photos to remain
available locally and to match their current Photos versions.

## iPhone trial

Open [the iPhone Xcode project](Apps/iOS/Chameo.xcodeproj), choose the **Chameo** scheme and select your iPhone. Select your team for both **Chameo** and **ChameoWidget** in Signing & Capabilities. Set the project build setting `CHAMEO_APP_ID` to your unique app identifier so the widget identifier and shared keychain group follow it. Enable Developer Mode on the phone and run the scheme. The target supports iOS 18 and later and uses the system tab bar appearance for the installed OS.

The three-page welcome introduces Camera, Library, and permission choices. Reopen it from Settings. Captures default to **Chameo (iPhone Test)**. Settings includes appearance, language, assisted capture, reminders, album selection, location, and local copies in Files. Open **Timelapse** in Library to play, share, or save a square MP4. The optional daily widget opens Camera or today’s Library. The front camera requires a physical device. Re-run the app from Xcode when free provisioning expires. See the [screen designs and trial checklist](docs/iphone-plan.md).

## Quick Start

Requirements:

- macOS 26 or newer.
- Apple Silicon Mac.
- Xcode 26 or newer with the macOS 26 SDK and Swift 6.2 or newer.

Build and launch the isolated local test app:

```bash
./script/build_and_run.sh
```

This produces `dist/test/Chameo (test).app` with the bundle identifier
`com.robertu.Chameo.test`. It uses separate preferences and the default Photos
album `Chameo (test)`. GitHub update checks and launch at login are unavailable
in this variant, so it can run alongside an installed release.

Build the local test bundle without launching it:

```bash
./script/build_app.sh --test
```

Build a release app bundle:

```bash
./script/build_app.sh --release
```

The script builds the SwiftPM executable, stages an `.app` bundle in `dist/`,
writes the required `Info.plist`, applies the development entitlements, signs
the app, and prints the bundle path. The release variant remains
`dist/Chameo.app` with GitHub updates enabled. The script automatically uses an
installed Apple Development or Developer ID Application certificate so macOS
can retain protected-resource permissions across rebuilds. Without one, it
warns and falls back to ad-hoc signing.

Set the app version in `VERSION`. The build script also writes a build number and build id into the bundle so Settings can display the exact build.

## GitHub Releases

GitHub releases are built for Apple Silicon, ad-hoc signed, and not notarized
by Apple. Final versions are published as stable releases; prerelease versions
are marked as prereleases. Both remain Stage 1 distribution for the owner and
selected testers until the [public-distribution requirements](docs/roadmap.md#conditional-distribution)
are complete.

The Homebrew cask clears quarantine from the installed `Chameo.app`, skipping
the usual first-launch Gatekeeper check. Install the latest stable test release
with this command.

```bash
brew install --cask robertu7/tap/chameo
```

The [Homebrew tap](https://github.com/robertu7/homebrew-tap) supports Apple Silicon
on macOS 26 or newer. Approve Camera and Photos access when prompted.
Sparkle provides in-app updates; Homebrew users can also run
`brew upgrade --cask robertu7/tap/chameo`.

Or install the disk image:

1. Download `Chameo-X.Y.Z-arm64.dmg` from
   [GitHub Releases](https://github.com/robertu7/Chameo/releases).
2. Open the disk image and drag `Chameo.app` onto the **Applications** shortcut.
3. Open Chameo. If macOS blocks it, choose **Open Anyway** in System Settings →
   Privacy & Security and confirm.
4. Approve the Camera and Photos permissions used by the app.

Because these test builds do not have a stable Developer ID signature, macOS
may request Camera, Photos, Location, or Notification permission again after an
update. Existing photos remain in Photos.app and are not part of the replaced
app bundle.

Chameo asks once before enabling daily update checks. The preference can be
changed in General Settings. When an update is found, Sparkle shows its standard
release-notes window; Chameo downloads, installs, and relaunches only after the
user chooses **Install Update**.

The release automation validates bundle metadata, architecture, signatures,
ZIP and disk-image contents, appcast XML, and published URLs. Sparkle continues
to use the signed ZIP for updates; the disk image is the first-install option.
The automation does not perform an installed-app end-to-end update or
Gatekeeper test.

After publishing a stable release and its appcast, the release workflow updates
`Casks/chameo.rb` in `robertu7/homebrew-tap` with the published DMG's SHA-256.
The `release` environment's `HOMEBREW_TAP_SSH_KEY` secret is a deploy key with
write access to that tap. Prereleases and retries of older releases leave the
cask on the latest stable version. Rerun the Homebrew job to recover a failed
tap update.

The owner confirmed a real Sparkle update/relaunch with reminder cleanup and
the complete photo workflow on October 3, 2026. See the
[manual validation record](docs/testing/daily-workflows.md) for remaining checks.

## Permissions

Chameo asks for permissions only when needed:

- Camera: required for live preview and capture.
- Photos: required to create/use the album, save photos, list library items, and delete photos from Photos.
- Location: optional, only when `Add Location to Photos` is enabled. Saves geographic coordinates, which may accompany shared photos.
- Notifications: requested when reminders are enabled. Timelapse completion appears in the app.
- Pictures folder: read/write sandbox access supports local originals in `~/Pictures/Chameo`.
- User-selected files: used only for the timelapse destination chosen in the standard Save dialog.

Library deletion removes the original photo from Photos. Photos may move deleted items to Recently Deleted according to the system Photos behavior.

## Documentation

- [Architecture](docs/architecture.md)
- [Development](docs/development.md)
- [Permissions & Privacy](docs/permissions.md)
- [Production Readiness](docs/production-readiness.md)
- [Roadmap](docs/roadmap.md)
- [Changelog](CHANGELOG.md)
