# Roadmap

Chameo is a validated personal daily-selfie tool. The roadmap prioritizes
reliable daily capture and timelapse creation before broader library, automation,
or distribution work.

## Now: Daily Use

Use the capture, reminder, and timelapse workflows regularly. Prioritize fixes
for capture loss, inability to save or export, and reminder failures before
expanding the feature set.

The owner confirmed the complete photo workflow and reminders/Sparkle
update workflow as validated on October 3, 2026. See the
[validation record](testing/daily-workflows.md) for scope and remaining checks.
Finish native accessibility, permission recovery, and launch-at-login checks;
repeat workflow checks when relevant behavior changes.

## Later

The [iPhone design and implementation plan](iphone-plan.md) covers the personal
device trial, screen designs, shared Swift package, and platform-specific code.

### Capture Experience

- Reconsider a previous-selfie ghost overlay if the current face guide and
  automatic alignment still produce inconsistent timelapses.
- If an iPhone capture companion is pursued, evaluate AVFoundation smart
  framing on supported Center Stage front cameras as a progressive enhancement,
  not a baseline requirement.
- Keep generative photo extension out of the normal capture and alignment
  pipeline. If explored, make it an explicitly labeled, opt-in post-capture
  action, preserve the original photo, and complete a privacy review before
  sending selfies to a cloud service. Evaluate Image Playground for its
  system-provided creative workflow; do not depend on the Photos Spatial
  Reframe feature unless Apple publishes a developer API.

### Automation

- Add Shortcuts/App Intents for `Take Chameo` and `Create Timelapse` after those
  workflows are stable.

## Conditional Distribution

GitHub publishes stable releases for final versions and prereleases for
prerelease versions. The GitHub release designation does not change Stage 1's
ad-hoc signing and lack of notarization; v0.5.1 is a stable GitHub release.

Complete these requirements before moving beyond Stage 1 test distribution:

- Select and manage the intended Developer ID or Mac App Store distribution identity; local builds already prefer an installed stable development identity over ad-hoc signing.
- Add notarization.
- Publish a privacy policy for public distribution.
- Manually validate installation, update, relaunch, Gatekeeper, and permission
  persistence on a clean Mac.

## Completed

- Added Apple Silicon CI for pull requests and `main`, plus tag-triggered public
  GitHub releases with prerelease status determined by the version.
- Validated the complete photo workflow, including real Photos/iCloud and
  Timelapse export/playback, and reminders across sleep/wake plus a real
  Sparkle update/relaunch with cleanup (owner-confirmed October 3, 2026).
- Added pinned Sparkle updates with daily opt-in checks, manual checking,
  user-confirmed installation, signed archives, signed release notes, and a
  signed GitHub Pages appcast.
- Added automated release validation for versions, changelog notes, bundle
  contents, signatures, architecture, appcast XML, and published URLs.
- Replaced the scrolling Library list with a month calendar showing captured,
  pending, missed, future, and pre-tracking days.
- Added hover and keyboard-focus day previews with thumbnails, capture time,
  location, multiple-photo selection, and inline deletion.
- Added a shared Photos-backed daily-status model used by both Library and the
  menu bar.
- Added a menu-bar completion indicator that opens Camera while today's Chameo
  is pending and today's Library entry after capture.
- Refreshed the daily completion state after saves, deletion, album changes,
  Library reloads, app activation, wake, and calendar-day changes.
- Completed the 30-day personal validation trial.
- Added timelapse generation using every saved Chameo across the complete
  history, exported chronologically as a square 1080 x 1080
  H.264 MP4 at 10 photos per second through the standard Save dialog.
- Added Timelapse date-range dropdowns for All Photos, Month, and Year,
  with 5/10/15 photos-per-second controls and a live count
  and duration summary. All Photos and 10 photos/sec remain the defaults.
- Removed the rolling 30-day Library summary after the validation trial.
- Added Camera, Photos, Location, and Notifications permission recovery actions.
- Added permission-denied status near the action requiring permission.
- Changed Library deletion to remove the original Photos asset behind inline
  confirmation.
- Added loading state for Library reverse geocoding.
- Added the Library empty-state `Take First Chameo` action.
- Renamed preview `Cancel` to `Retake` and added contextual Return and Escape
  keyboard actions.
- Added optional automatic face alignment with square output and fallback to the
  original photo when alignment fails.
- Added system-preferred camera support with Continuity Camera and reliable
  built-in-camera fallback.
- Added on-device Vision face-capture quality scoring with advisory retake
  guidance calibrated from the user's accepted photos.
- Added advisory on-device live framing guidance for face position, size,
  eye-line, and stability, with a green Ready state and no capture gating.
- Added an opt-in silent 3-second hands-free countdown that cancels when framing
  is lost and keeps the normal preview, Retake, and Save flow.
- Automatically recreate the configured Photos album on the next save if it was
  deleted externally.
