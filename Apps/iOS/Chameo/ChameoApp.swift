import AVFoundation
import ChameoCore
import Photos
import SwiftUI

private enum Destination { case camera, library }

struct Draft: Identifiable {
    let id = UUID()
    let date: Date
    let data: Data
    let image: UIImage
    let quality: FaceCaptureQualityEvaluation
}

@main
struct ChameoPhoneApp: App {
    @AppStorage("phoneAppearance") private var appearance: PhoneAppearance = .system
    @UIApplicationDelegateAdaptor(PhoneDelegate.self) var delegate
    @StateObject private var language = LocalizationController()
    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(delegate)
                .environmentObject(language)
                .environment(\.locale, language.displayLocale)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}

private struct HomeView: View {
    @EnvironmentObject private var delegate: PhoneDelegate
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var album = PhoneAlbum()
    @State private var tab = Destination.camera
    @State private var selectedDay = Date()
    @State private var draft: Draft?
    @State private var settings = false
    @AppStorage(AppPreferenceKey.hasCompletedPermissionOnboarding) private var onboarded = false

    var body: some View {
        Group {
            if !onboarded {
                PhoneOnboarding(album: album) { onboarded = true }
            } else if let photo = draft {
                ReviewView(photo: photo, album: album, retake: { draft = nil }) {
                    selectedDay = photo.date
                    tab = .library
                    draft = nil
                }
            } else { mainTabs }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .background { tab = .camera }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await album.refresh()
            Task { await ReminderService.refreshRemindersFromStoredSettings() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            Task { await album.refresh(); await ReminderService.refreshRemindersFromStoredSettings() }
        }
        .onOpenURL { url in
            guard url.scheme == "chameo-phone", url.host == "today" else { return }
            Task {
                await album.refresh()
                selectedDay = Date()
                settings = false
                tab = album.status(on: selectedDay) == .captured ? .library : .camera
            }
        }
        .phoneMessage($album.notice)
        .onChange(of: delegate.openCamera, initial: true) {
            if delegate.openCamera { tab = .camera; settings = false; delegate.openCamera = false }
        }
        .sheet(isPresented: $settings) { PhoneSettings(album: album) }
    }

    private var mainTabs: some View {
        TabView(selection: $tab) {
            Tab("Camera", systemImage: "camera", value: Destination.camera) {
                CaptureView(active: tab == .camera && scenePhase == .active && draft == nil && !settings) { draft = $0 }
            }
            Tab("Library", systemImage: "photo.stack", value: Destination.library) {
                LibraryView(album: album, day: $selectedDay, openSettings: { settings = true },
                            openCamera: { tab = .camera })
            }
        }
    }
}

struct PhoneToolbarButton: ToolbarContent {
    let title: LocalizedStringKey
    let symbol: String
    var placement: ToolbarItemPlacement = .topBarTrailing
    var isDisabled = false
    let action: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some ToolbarContent {
        if #available(iOS 26, *) {
            ToolbarItem(placement: placement) {
                button
                    .buttonStyle(.glass(reduceTransparency || contrast == .increased ? .regular : .clear))
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: placement) {
                button
                    .buttonStyle(.plain)
                    .background(.regularMaterial, in: Circle())
            }
        }
    }

    private var button: some View {
        Button(action: action) {
            let icon = Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            if #available(iOS 26, *) {
                icon.frame(width: 24, height: 24)
            } else {
                icon.frame(width: 44, height: 44).contentShape(Circle())
            }
        }
        .accessibilityLabel(title)
        .disabled(isDisabled)
    }
}

struct SettingsLink: View {
    @Environment(\.openURL) private var openURL
    var body: some View {
        Button("Open Settings") {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
    }
}

private struct CameraIntent: Equatable {
    let active: Bool
    let retry: Int
}

private struct CaptureView: View {
    let active: Bool
    let review: (Draft) -> Void
    @AppStorage("showFaceGuide") private var showGuide = true
    @AppStorage(AppPreferenceKey.handsFreeCountdown) private var auto = false
    @AppStorage(AppPreferenceKey.autoAlignPhotos) private var align = true
    @State private var rear = false
    @State private var previewSize = CGSize.zero
    @State private var evaluator = LiveFramingGuidanceEvaluator(verticalGuide: .oval)
    @State private var guidance = LiveFramingGuidanceState.neutral
    @State private var countdown = SelfieCountdown()
    @State private var camera = FrontCamera()
    @State private var permission = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var ready = false
    @State private var taking = false
    @State private var error: String?
    @State private var retry = 0

    private var fixture: Data? {
        #if DEBUG && targetEnvironment(simulator)
        return ProcessInfo.processInfo.environment["CHAMEO_TEST_JPEG"].flatMap { Data(base64Encoded: $0) }
        #else
        return nil
        #endif
    }

    var body: some View {
        Group {
            if permission == .authorized || fixture != nil {
                NavigationStack {
                    VStack(spacing: 0) {
                        Spacer(minLength: 12)
                        if ready {
                            shutterControls
                        } else if let error {
                            ContentUnavailableView {
                                Label("Camera unavailable", systemImage: "camera")
                            } description: { Text(error) } actions: { Button("Try Again") { retry += 1 } }
                            Spacer()
                        } else {
                            ProgressView()
                            Spacer()
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background {
                        if ready { viewfinder.ignoresSafeArea() }
                        else { Color(uiColor: .systemBackground).ignoresSafeArea() }
                    }
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.hidden, for: .navigationBar, .tabBar)
                    .toolbar {
                        if FrontCamera.canSwitch || fixture != nil {
                            PhoneToolbarButton(title: "Switch camera", symbol: "camera.rotate", isDisabled: taking) {
                                rear.toggle()
                                ready = false
                                retry += 1
                            }
                        }
                    }
                }
            } else {
                NavigationStack {
                    ContentUnavailableView {
                        Label("Camera access", systemImage: "camera")
                    } description: { Text("Use the front camera to take your daily Chameo.") }
                    actions: {
                        if permission == .notDetermined {
                            Button("Continue") {
                                Task {
                                    _ = await AVCaptureDevice.requestAccess(for: .video)
                                    permission = AVCaptureDevice.authorizationStatus(for: .video)
                                    retry += 1
                                }
                            }.buttonStyle(.borderedProminent)
                        } else { SettingsLink() }
                    }
                    .navigationTitle("Camera")
                }
            }
        }
        .task(id: CameraIntent(active: active, retry: retry)) {
            if active { await start() }
            else { ready = false; camera.stop() }
        }
        .onChange(of: active && ready && auto && showGuide && !taking) { _, enabled in
            if !enabled { countdown = SelfieCountdown() }
        }
        .onDisappear { ready = false; camera.stop() }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.wasInterruptedNotification, object: camera.session)) { _ in
            ready = false
            error = CameraFailure.interrupted.localizedDescription
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.interruptionEndedNotification, object: camera.session)) { _ in
            retry += 1
        }
        .onReceive(NotificationCenter.default.publisher(for: AVCaptureSession.runtimeErrorNotification, object: camera.session)) { _ in
            ready = false
            error = CameraFailure.unavailable.localizedDescription
        }
    }

    private var guideColor: Color {
        if countdown.displayedCount != nil { return .green }
        switch guidance {
        case .neutral: return .white
        case .adjusting: return .orange
        case .ready: return .green
        }
    }

    private var viewfinder: some View {
        GeometryReader { proxy in
            ZStack {
                if let fixture, let image = UIImage(data: fixture) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .clipped()
                } else {
                    CameraPreview(session: camera.session)
                }

                if showGuide {
                    let rect = FaceGuideGeometry.rect(in: proxy.size)
                    Ellipse()
                        .stroke(guideColor,
                                style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                        .shadow(color: .black.opacity(0.45), radius: 1)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                }
            }
            .onChange(of: proxy.size, initial: true) { previewSize = proxy.size }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var shutterControls: some View {
        VStack(spacing: 14) {
            if showGuide, let hint = countdown.displayedCount.map(String.init) ?? guidance.title {
                Label(hint, systemImage: countdown.displayedCount != nil ? "timer" : guidance == .ready ? "checkmark" : "viewfinder")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.black.opacity(0.74), in: Capsule())
            }
            Button(action: capture) {
                Circle().fill(.white).frame(width: 62, height: 62)
                    .padding(4)
                    .background(.black.opacity(0.36), in: Circle())
                    .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Take Chameo")
            .disabled(taking)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
    }

    private func start() async {
        countdown = SelfieCountdown()
        guidance = evaluator.reset()
        permission = AVCaptureDevice.authorizationStatus(for: .video)
        if fixture != nil { ready = true; return }
        guard permission == .authorized else { return }
        error = nil
        do {
            try await camera.start(rear: rear, guidance: showGuide) { frame in
                Task { @MainActor in
                    guard ready, !taking else { return }
                    guidance = evaluator.evaluate(frame: frame, previewSize: previewSize, mirrored: !rear)
                    guard showGuide, auto else { return }
                    if countdown.update(ready: guidance == .ready, inGuide: evaluator.isInsideOval, at: .now) {
                        capture()
                    }
                }
            }
            if !Task.isCancelled {
                ready = true
            }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription; ready = false }
        }
    }

    private func capture() {
        guard !taking else { return }
        taking = true
        countdown = SelfieCountdown()
        Task {
            defer { taking = false }
            do {
                let date = Date()
                let data: Data
                if let fixture { data = fixture } else { data = try await camera.capture() }
                let quality = await FaceCaptureQualityService.evaluation(from: data)
                let processed = align ? await FaceAlignmentService.alignmentResult(from: data).data : data
                guard active else { return }
                guard let image = UIImage(data: processed) else { throw CameraFailure.captureFailed }
                review(Draft(date: date, data: processed, image: image, quality: quality))
            } catch {
                self.error = error.localizedDescription
                ready = false
            }
        }
    }
}

private struct ReviewView: View {
    let photo: Draft
    @ObservedObject var album: PhoneAlbum
    let retake: () -> Void
    let saved: () -> Void
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        let suggestion = CaptureQualityPolicy.suggestion(for: photo.quality, acceptedScores: CaptureQualityHistoryStore.acceptedScores())
        VStack(spacing: 16) {
            Text("Review").font(.headline)
            Image(uiImage: photo.image).resizable().scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityLabel("Captured selfie")
            if let error {
                Text(error).font(.callout)
                if album.authorization == .denied || album.authorization == .restricted { SettingsLink() }
            }
            if let suggestion {
                Label(suggestion.message, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .accessibilityLabel(L10n.format("Retake suggested. %@", suggestion.message))
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { reviewActions(suggestRetake: suggestion != nil) }
                    .fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 12) { reviewActions(suggestRetake: suggestion != nil) }
            }
            .controlSize(.large)
            .buttonBorderShape(.capsule)
            .disabled(saving)
        }
        .padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background).interactiveDismissDisabled()
    }

    @ViewBuilder
    private func reviewActions(suggestRetake: Bool) -> some View {
        let retakeButton = Button("Retake", action: retake)
        let saveTitle: LocalizedStringKey = saving ? "Saving…" : suggestRetake ? "Save Anyway" : "Save to Photos"
        let saveButton = Button(saveTitle, action: save).accessibilityIdentifier("SaveReviewedPhoto")
        if suggestRetake {
            retakeButton.buttonStyle(.borderedProminent)
            saveButton.buttonStyle(.bordered)
        } else {
            retakeButton.buttonStyle(.bordered)
            saveButton.buttonStyle(.borderedProminent)
        }
    }

    private func save() {
        guard !saving else { return }
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do { try await album.save(photo.data, date: photo.date); CaptureQualityHistoryStore.recordAccepted(photo.quality); saved() }
            catch {
                self.error = album.readable ? error.localizedDescription : String(localized: "Allow Photos access to save this Chameo.")
            }
        }
    }
}
