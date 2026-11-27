# Chameo for iPhone

**Design and implementation plan · 25 November 2026**

**Repository review** · `ba918a6` · Design baseline for the personal trial

**Recommendation: refactor incrementally.** First prove front-camera capture and a Photos album save on the owner’s iPhone. Then move the daily capture rules and their tests into a small local Swift package, used by both apps. Keep a native iPhone app and the existing Mac menu bar app in the same repository. A desktop UI rewrite would add work before we know whether the phone experience is worth using every day.

The first milestone is a seven-day personal trial covering capture, review, save and calendar browsing. Add reminders, capture assistance and timelapse in the order the trial justifies. The [earlier iOS feasibility study](research/ios-support.md) covers the broader port. Two details have changed since that study: the current manifest requires macOS 26, and the first distribution target is the owner’s phone using Xcode Personal Team signing. [Current package manifest](../Package.swift) · [Apple account and provisioning limits](https://developer.apple.com/help/account/basics/about-your-developer-account/)

The first trial target is now in [Apps/iOS](../Apps/iOS/Chameo.xcodeproj). Its shared day rules and album writes live in [ChameoCore](../Packages/ChameoCore/Package.swift). The source review and milestone order below describe the original trial. The current iPhone target also includes the three-page Mac-style welcome, four Settings categories, live framing and alignment, local reminders, named albums, local copies, location tagging, photo actions, MP4 export, and a daily widget. The iPhone project compiles the existing Mac service and model sources for matching behavior on both platforms. Camera hardware and provisioning still require an iPhone.

## The iPhone experience

### Camera, Review and Library

![Three iPhone concepts showing the live face guide and shutter, photo review, and calendar Library with the selected day’s photos.](design/iphone/capture-and-library.jpg)

Camera and Library are the two destinations in the floating Liquid Glass tab bar. Open Camera by default, including after today’s capture. Opening the Today widget shows the saved day in Library when available. Give the shutter its own control above navigation. The Mac app’s amber guide can overlay the live image as capture assistance becomes available.

Review takes over the screen. Retake discards the in-memory shot. Save to Photos commits the approved image once and selects its day in Library. A save failure retains the draft for retry. The mockup zooms between live view and review; the implementation should preserve the intended framing and show exactly the orientation and crop that will be saved. Keep Mac mirroring behavior intact when implementing the iPhone choice.

### Photo detail and timelapse

![Three iPhone concepts showing a saved photo and filmstrip, timelapse settings, and video playback and sharing.](design/iphone/detail-and-timelapse.jpg)

Tap a thumbnail to see the whole photo, swipe between captures from that day, and return to the same calendar selection. When export ships, add a visible **Create Timelapse** action near the Library month controls. The Library concept above predates this entry point.

Use a single sheet for range, speed, progress and the result. Offer all photos, month or year, and 5, 10 or 15 photos per second. Show the count and resulting duration before export. The default of 10 photos/sec turns 30 photos into a three-second video. Include progress for iCloud retrieval, cancellation, retry with the same choices, playback and system sharing. Explain an empty range in place. Closing the sheet restores the selected day. [Apple guidance on sheets](https://developer.apple.com/design/human-interface-guidelines/sheets)

### First camera visit, Settings and Reminders

![Three iPhone concepts showing the camera permission explanation, grouped settings, and an enabled daily reminder.](design/iphone/permissions-and-settings.jpg)

**Permissions.** Continue on the first Camera visit opens the system camera prompt. Ask for Photos access on first save or Library visit, notifications when reminders are enabled, and location only when someone turns on location tagging. Preserve an unsaved preview during permission recovery while the process is alive. Distinguish partial library visibility from an empty album. [Apple privacy guidance](https://developer.apple.com/design/human-interface-guidelines/privacy)

**Settings.** Open Settings from the gear in the Library toolbar and show controls as their features ship. Use a separate **Chameo (iPhone Test)** album for the trial; the mockup shows the release name. Keep location off by default. For reminders, show the next occurrence only after scheduling succeeds. A denied permission should offer Open Settings. A notification opens Camera while preserving any pending review.

**Readability.** Use system glass for floating controls and navigation, with solid surfaces behind settings and schedule details. Community reports of labels fading over busy backgrounds suggest a specific device test: exercise tab selection over a bright window, a patterned shirt and a dim room. Check Reduce Transparency, Increase Contrast, VoiceOver, large text and focus restoration after closing a sheet. Community feedback motivates this test; the screenshots are concepts and device behavior still needs verification. [Apple materials guidance](https://developer.apple.com/design/human-interface-guidelines/materials) · [Apple navigation guidance](https://developer.apple.com/videos/play/wwdc2025/356/) · [iPhone user discussion](https://www.reddit.com/r/ios/comments/1nokj5h/)

## What the repo can share

| Area | Current implementation | Maintenance decision |
| --- | --- | --- |
| Products and packaging | The [root manifest](../Package.swift) exposes one executable, with a Sparkle dependency and a Mac-specific framework search path. The [bundle script](../script/build_app.sh) stages the binary, framework and resources. | Keep the executable name, Mac build entry points, signing and release jobs. Add an iOS Xcode app target with its own identity, purpose strings and assets. Link both products to a local library. |
| Day and calendar rules | [DailyCaptureStatus](../Packages/ChameoCore/Sources/ChameoCore/DailyCaptureStatus.swift) computes day status from dates, a calendar and history availability. Its accessibility copy calls L10n. [LibraryCalendarSnapshot](../Sources/Chameo/Models/LibraryCalendarSnapshot.swift) groups [ChameoAsset](../Sources/Chameo/Models/ChameoAsset.swift) values that wrap PHAsset and gets its display locale from L10n. | Extract the date index and status calculation first. Keep localized labels at the presentation edge initially. Pass the calendar in. Share grouping when both callers need it, preserving multiple photos per day, sorting and timezone invalidation. |
| Camera and review | [CameraSessionController](../Sources/Chameo/Services/CameraSessionController.swift) combines serialized session work with Continuity/external camera discovery. [CaptureReviewStore](../Sources/Chameo/Stores/CaptureReviewStore.swift) already has closure-based capture/save methods, yet its concrete path uses location, local copies and Mac preview types. | Give iPhone its own front-camera selection, preview layer, rotation, interruption handling and foreground lifecycle. Reuse the draft and single-operation rules through the existing closure seam once the preview payload can carry encoded data without a platform image type. Preserve Mac camera selection and unmirrored still capture. |
| Photos and local copies | [PhotoLibraryService](../Sources/Chameo/Services/PhotoLibraryService.swift) combines PhotoKit album operations with NSImage thumbnails. The [album coordinator](../Packages/ChameoCore/Sources/ChameoCore/PhotoAlbumCoordinator.swift) coalesces concurrent requests but its default lookup points back to that module. [CapturePhotoSaveService](../Sources/Chameo/Services/CapturePhotoSaveService.swift) already treats Photos as the commit point. | Share album lookup, creation and persistence when wiring the iPhone save. Move the coordinator’s lookup with it. Keep thumbnail display types at each app edge and preserve request cancellation. A Mac local-copy failure after a successful Photos write remains a warning. iPhone needs no desktop file-copy step. |
| Library state | [LibraryStore](../Sources/Chameo/Stores/LibraryStore.swift) ignores stale reload generations and guards against a late save refreshing the wrong album. Deletion also knows about the Mac local-copy store and Trash. | Preserve reload ordering on both platforms. Keep Mac deletion and Trash policy in its app. For partial access, show confirmed captures and mark unobservable history unknown. Test this explicitly before reusing Mac completion logic. |
| Reminders and export | [ReminderSchedule](../Sources/Chameo/Models/ReminderSchedule.swift) calculates the next date. [ReminderService](../Sources/Chameo/Services/ReminderService.swift) also manages Mac update suspension. [TimelapseSelection](../Sources/Chameo/Models/TimelapseSelection.swift) orders and filters generic items. The [export controller](../Sources/Chameo/Stores/TimelapseExportController.swift) uses a save panel and Finder. | Move schedule and selection rules with their tests when the features ship. Keep notification-tap routing and update hooks in the appropriate host. Evaluate the [existing writer and image-loader seam](../Sources/Chameo/Services/TimelapseService.swift) for reuse with a supplied output URL. iPhone presents a temporary movie and share sheet; Mac retains its save panel, local originals and file bookmarks. |
| Localization | [Localization lookup](../Sources/Chameo/Support/Localization.swift) uses bundle-aware lookup, while the Mac build script copies language folders into the staged app. | Preserve English, Simplified Chinese and Traditional Chinese. Keep a single source for shared strings and app-specific purpose strings in each host. If strings move into package resources, update Mac staging and verify lookup in the installed bundle as well as in tests. |

## Target layout and ownership

Proposed layout, with directories introduced as each milestone needs them:

~~~text
Package.swift                    Existing Mac executable and tests; depends on local core
Sources/Chameo/                  Mac app shell, views and desktop integrations
Tests/ChameoTests/               Mac integration, UI and packaging-related regressions
Packages/ChameoCore/             Shared Swift library with its own manifest and tests
Apps/iOS/                        Xcode iPhone app target, views, resources and app tests
~~~

Both apps depend on ChameoCore. A standalone local package lets the iOS project resolve its shared code independently of the Mac executable’s Sparkle package graph. Start with one library target. Expose only the value types and operations the hosts call, keeping helpers internal. A shared PhotoKit implementation can live in the package where both platforms need it. Introduce another target only if an actual dependency or test suite needs isolation.

Place each rule and its tests under the same owner. A change to what counts as a captured day should be made once and exercised on both platforms. A change to the iPhone tab bar or the Mac popover should touch only its host. Use conditional compilation for small framework differences in an adapter. Keep lifecycle, navigation, and file destination policies in separate host files so each has one readable path. Preserve preference keys and migration behavior for existing Mac users.

## Implementation order and acceptance checks

1. **Prove the device path.** Confirm the phone’s OS and a compatible Xcode, add the iPhone target with a unique bundle ID, and run via Personal Team signing. Start with the front camera, an in-memory review and a write into the test album. On the phone verify rotation, a shirt with lettering, permission recovery, and a save after an interruption. Log whether album reads and writes succeed under limited access. Use observed capabilities to determine which actions are available.
2. **Extract one shared rule end to end.** Move daily status and the date index into the local package. Have the Mac Library/menu bar and iPhone Library call the same implementation. Move the matching [date tests](../Packages/ChameoCore/Tests/ChameoCoreTests/DailyCaptureStatusTests.swift) and update imports and access levels. Keep the [snapshot integration tests](../Tests/ChameoTests/LibraryCalendarSnapshotTests.swift) with their host while they instantiate LibraryStore and PHAsset fixtures. Verify midnight, timezone changes, unavailable history and two captures on one day.
3. **Finish the daily loop.** Replace the device spike’s album code with the shared persistence path. Preserve single-flight save and draft retention under rapid taps or errors. A committed PhotoKit write followed by a failed readback needs reconciliation using the created asset identifier before offering a retry. Check app foregrounding, first launch, a deleted album, duplicate same-day shots, an externally edited photo and Mac test/release album isolation. Give iPhone its tab bar, review, permission recovery, photo detail and calendar views.
4. **Run the one-week trial.** Record framing-related retakes, missed captures and trouble finding saved shots. Use a rebuild with the same bundle ID and team when the free provisioning profile expires. Confirm earlier test-album photos are visible. Check VoiceOver and large text on hardware. The trial passes when the owner can take, save and find a daily selfie, including after renewal.
5. **Extend by feature.** For inconsistent framing, port live guidance, alignment and hands-free countdown with their policies and tests. Cancel the countdown on lost readiness and preserve the original if alignment fails. For missed days, reuse scheduling and reconciliation rules, verify one-time/daily/weekly changes, completed-day suppression and permission denial. For export, test stable chronological ordering, iCloud-only originals, cancellation, temporary-file cleanup, playback and sharing. A 30-photo selection at 10 photos/sec should play for about three seconds.

## How to verify each refactor

- **Shared package.** Run its tests explicitly with `swift test --package-path Packages/ChameoCore` after the package exists. Exercise the same rules on the iOS Simulator through an Xcode scheme/test plan. A root SwiftPM test run alone does not run a dependency package’s test suite.
- **Mac host.** Retain the [current CI checks](../.github/workflows/ci.yml): release-tooling tests, root Swift tests, strict concurrency build, ad-hoc bundle build and bundle verification. Smoke-test the staged app for localization, Photos saving, local-copy warnings and the menu-bar entry point when their dependencies move. Keep the [Mac architecture guide](architecture.md) aligned with the code as migrations land.
- **iPhone host.** Add a simulator build/test job for the iPhone scheme. Use fixture photos for navigation, denied/limited permission UI, draft retries and date changes. Exercise physical camera behavior, actual permission changes, Photos/iCloud access, notification delivery and accessibility on the phone. Keep Personal Team credentials on the developer’s Mac.
- **Scope of this review.** Findings come from the manifest, implementation, tests, build scripts and CI at the revision above. The layout and commands for new targets are proposed. Cross-platform compilation, iOS behavior and the nine screen concepts still require implementation and device validation.
