import AVFoundation
import Photos
import SwiftUI

struct PhoneOnboarding: View {
    @ObservedObject var album: PhoneAlbum
    let finish: () -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page = 0
    @State private var camera = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var requesting = false
    @AccessibilityFocusState private var headingFocused: Bool

    private var title: LocalizedStringKey {
        switch page {
        case 0: "Capture with confidence"
        case 1: "See your story grow"
        default: "Camera and Photos"
        }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let inset: CGFloat = proxy.size.height < 440 ? 16 : 24
                VStack(alignment: .leading, spacing: inset) {
                    if page < 2 {
                        let width = min(520, proxy.size.width - inset * 2)
                        let height = min(width / 1.55, proxy.size.height * (typeSize.isAccessibilitySize ? 0.15 : 0.44))
                        Color.clear.frame(height: height)
                            .overlay { artwork }
                            .clipShape(.rect(cornerRadius: 20))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(page == 0 ? "Chameo Camera feature preview" : "Chameo Library feature preview")
                        heading
                        Text(page == 0 ? "Use live framing guidance to keep every Chameo consistent." : "Review your daily photos and turn your history into a timelapse.")
                            .font(.title3).foregroundStyle(.secondary)
                    } else {
                        ViewThatFits(in: .vertical) {
                            permissionPage(compact: false)
                            permissionPage(compact: true)
                        }
                    }
                }
                .frame(maxWidth: 520, alignment: .topLeading)
                .padding(inset)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Welcome to Chameo").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if page > 0 { ToolbarItem(placement: .cancellationAction) { Button("Back", systemImage: "chevron.backward") { page -= 1 } } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 18) {
                    HStack(spacing: 7) {
                        ForEach(0..<3) { index in Circle().fill(index == page ? Color.accentColor : Color.secondary.opacity(0.35)).frame(width: 7, height: 7) }
                    }.accessibilityElement().accessibilityLabel(L10n.format("Step %lld of %lld", Int64(page + 1), Int64(3)))
                    Button { if page == 2 { finish() } else { page += 1 } } label: {
                        Text(page == 2 ? "Continue" : "Next").font(.headline).frame(maxWidth: 450).padding(.vertical, 5)
                    }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
                }.padding(.horizontal, 24).padding(.vertical, 16).background(.bar)
            }
        }
        .disabled(requesting)
        .onChange(of: page) { headingFocused = true }
        .task(id: phase) {
            if phase == .active { camera = AVCaptureDevice.authorizationStatus(for: .video); await album.refresh() }
        }
    }

    private var heading: some View {
        Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            .accessibilityFocused($headingFocused)
    }

    private func permissionPage(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 20) {
            if !compact {
                Image(systemName: "hand.raised.fill").font(.system(size: 56))
                    .foregroundStyle(.tint).accessibilityHidden(true)
            }
            heading
            if !compact { Text("Choose access now or when you first use each feature.").foregroundStyle(.secondary) }
            VStack(spacing: compact ? 8 : 16) {
                permission("Camera", "Take your daily Chameo.", icon: "camera.fill", allowed: camera == .authorized,
                           canAsk: camera == .notDetermined, limited: false, compact: compact) {
                    _ = await AVCaptureDevice.requestAccess(for: .video)
                    camera = AVCaptureDevice.authorizationStatus(for: .video)
                }
                Divider()
                permission("Photos", "Save Chameos in a dedicated album.", icon: "photo.stack", allowed: album.readable,
                           canAsk: album.authorization == .notDetermined, limited: album.authorization == .limited, compact: compact) {
                    await album.requestAccess()
                }
            }.padding().background(.background, in: .rect(cornerRadius: 20))
        }
    }

    private static let art: [UIImage] = ["onboarding-portrait", "onboarding-story"].map { name in
        guard let path = Bundle.main.path(forResource: name, ofType: "png"), let image = UIImage(contentsOfFile: path) else {
            assertionFailure("Missing onboarding image: \(name)")
            return UIImage()
        }
        return image
    }

    private var artwork: some View {
        Image(uiImage: Self.art[page])
            .resizable().scaledToFill()
            .overlay {
                if page == 0 {
                    GeometryReader { proxy in
                        Ellipse().stroke(.green, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            .frame(width: proxy.size.width * 0.38, height: proxy.size.height * 0.55)
                            .position(x: proxy.size.width * 0.52, y: proxy.size.height * 0.40)
                    }
                }
            }

    }

    private func permission(_ title: LocalizedStringKey, _ description: LocalizedStringKey, icon: String, allowed: Bool,
                            canAsk: Bool, limited: Bool, compact: Bool, request: @escaping () async -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.headline)
            if !compact { Text(description).font(.subheadline).foregroundStyle(.secondary) }
            if allowed { Label(limited ? "Limited Access" : "Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
            else if canAsk {
                Button("Allow") { requesting = true; Task { await request(); requesting = false } }.buttonStyle(.bordered)
            } else { SettingsLink() }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
