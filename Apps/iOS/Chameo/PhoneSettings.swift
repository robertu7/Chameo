import Photos
import QuickLook
import SwiftUI
import UserNotifications

enum PhoneAppearance: String {
    case system, light, dark

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

struct PhoneSettings: View {
    @AppStorage("phoneAppearance") private var appearance: PhoneAppearance = .system
    @ObservedObject var album: PhoneAlbum
    @EnvironmentObject private var language: LocalizationController
    @Environment(\.dismiss) private var dismiss
    @AppStorage("showFaceGuide") private var guide = true
    @AppStorage(AppPreferenceKey.handsFreeCountdown) private var auto = false
    @AppStorage(AppPreferenceKey.autoAlignPhotos) private var align = true
    @AppStorage(AppPreferenceKey.reminderEnabled) private var reminding = false

    @State private var tour = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        Form {
                            Picker("Appearance", selection: $appearance) {
                                Text("language.automatic").tag(PhoneAppearance.system)
                                Text("Light").tag(PhoneAppearance.light)
                                Text("Dark").tag(PhoneAppearance.dark)
                            }
                            Picker("settings.language.picker", selection: Binding(get: { language.preference }, set: language.select)) {
                                ForEach(AppLanguage.allCases) { Text($0.pickerTitle).tag($0) }
                            }
                            LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—")
                            LabeledContent("Build", value: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—")
                        }.navigationTitle("General")
                    } label: { row("General", "gearshape.fill", .gray, language.preference.pickerTitle) }
                    NavigationLink {
                        Form {
                            Section {
                                Toggle("Framing Guide", isOn: $guide)
                                if guide { Toggle("Auto Capture", isOn: $auto) }
                            } footer: { Text("Hold still inside the guide for a silent three-second countdown when Auto Capture is on.") }
                            Section {
                                Toggle("Face Alignment", isOn: $align)
                            } footer: { Text("Align facial landmarks for consistent square photos. If alignment is unavailable, keep the original.") }
                            Button("Reset to Defaults") {
                                guide = true
                                auto = false
                                align = true
                            }
                        }.navigationTitle("Capture")
                    } label: { row("Capture", "camera.fill", .orange, L10n.string(guide ? "Framing Guide" : "Manual")) }
                    NavigationLink { PhoneReminderSettings() } label: {
                        row("Reminders", "bell.fill", .red, L10n.string(reminding ? "On" : "Off"))
                    }
                    NavigationLink { PhotoSettings(album: album) } label: {
                        row("settings.photos.section", "photo.on.rectangle.angled", .teal, album.name)
                    }
                }
                Section {
                    Button("Welcome to Chameo", systemImage: "book.pages") { tour = true }
                }
            }
            .fullScreenCover(isPresented: $tour) { PhoneOnboarding(album: album) { tour = false } }
            .navigationTitle("Settings")
            .toolbar { Button("Done") { dismiss() } }
        }.preferredColorScheme(appearance.colorScheme)
    }

    private func row(_ title: LocalizedStringKey, _ icon: String, _ color: Color, _ value: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(value).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 3)
        } icon: {
            Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(color.gradient, in: .rect(cornerRadius: 9))
        }
    }
}

private struct PhotoSettings: View {
    @ObservedObject var album: PhoneAlbum
    @AppStorage(AppPreferenceKey.saveLocation) private var location = false
    @State private var copies = LocalPhotoConfiguration().isEnabled
    @State private var albums: [String] = []
    @State private var creating = false
    @State private var working = false
    @State private var name = ""
    @State private var message: String?
    @State private var folder: URL?
    @State private var preview: URL?
    @State private var denied = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Form {
            Section {
                if album.readable {
                    Picker("Album", selection: Binding(get: { album.name }, set: { value in
                        album.select(value)
                    })) {
                        ForEach(Array(Set(albums + [album.name])).sorted(), id: \.self) { Text($0).tag($0) }
                    }
                    Button("New Album…", systemImage: "plus") { name = ""; creating = true }
                } else if album.authorization == .notDetermined {
                    Button("Allow Photos Access") { Task { await album.requestAccess(); reloadAlbums() } }
                } else { SettingsLink() }
            } header: { Text("Album") } footer: { Text("Used for new captures and Library.") }
            Section {
                Toggle("Add Location to Photos", isOn: $location)
                    .onChange(of: location) { if location { Task { _ = await album.location.requestPermission(); denied = album.location.isPermissionDenied } } }
                if location && denied { SettingsLink() }
            } header: { Text("Location") } footer: { Text("Saves geographic coordinates. Shared photos may include this location.") }
            Section {
                Toggle("Keep Local Copies", isOn: Binding(get: { copies }, set: { value in
                    Task { do { try await LocalPhotoStore.shared.setEnabled(value); copies = value } catch { message = error.localizedDescription } }
                }))
                Button("Browse Local Copies", systemImage: "folder") {
                    Task { do { folder = try await LocalPhotoStore.shared.activeFolderURL() } catch { message = error.localizedDescription } }
                }
            } header: { Text("Local Copies") } footer: { Text("Full-resolution copies are available in Files under On My iPhone → Chameo → Photos.") }
        }
        .disabled(working)
        .navigationTitle("settings.photos.section")
        .task(id: phase) { copies = await LocalPhotoStore.shared.settings().isEnabled; denied = album.location.isPermissionDenied; reloadAlbums() }
        .alert("New Photos Album", isPresented: $creating) {
            TextField("Album name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                working = true
                Task {
                    defer { working = false }
                    do { try await album.create(name); reloadAlbums() } catch { message = error.localizedDescription }
                }
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .sheet(isPresented: Binding(get: { folder != nil }, set: { if !$0 { folder = nil } })) {
            if let folder { LocalCopyBrowser(folder: folder) { url in self.folder = nil; preview = url } }
        }
        .quickLookPreview($preview)
        .phoneMessage($message)
    }

    private func reloadAlbums() {
        guard album.readable else { return }
        let result = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
        albums = result.objects(at: IndexSet(integersIn: 0..<result.count)).compactMap(\.localizedTitle)
    }
}

private struct LocalCopyBrowser: UIViewControllerRepresentable {
    let folder: URL
    let selected: (URL) -> Void
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let selected: (URL) -> Void
        init(_ selected: @escaping (URL) -> Void) { self.selected = selected }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { selected(url) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(selected) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.image], asCopy: true)
        picker.directoryURL = folder
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

extension View {
    func phoneMessage(_ message: Binding<String?>) -> some View {
        alert("Chameo", isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK") {}
        } message: { Text(message.wrappedValue ?? "") }
    }
}
