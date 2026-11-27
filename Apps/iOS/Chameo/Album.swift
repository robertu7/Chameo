import ChameoCore
import Photos
import SwiftUI
import WidgetKit

@MainActor
final class PhoneAlbum: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
    @Published private(set) var name = UserDefaults.standard.string(forKey: AppPreferenceKey.albumName) ?? "Chameo (iPhone Test)"
    @Published var notice: String?
    let location = LocationService()

    @Published private(set) var authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @Published private(set) var byDay: [Date: [PHAsset]] = [:]
    @Published private(set) var history = DailyCaptureDayIndex(captureDates: [])
    private let coordinator = PhotoAlbumCoordinator()
    private var generation = 0
    private var observing = false
    var readable: Bool { authorization == .authorized || authorization == .limited }

    func select(_ name: String) {
        guard self.name != name else { return }
        self.name = name
        UserDefaults.standard.set(name, forKey: AppPreferenceKey.albumName)
        byDay = [:]
        history = DailyCaptureDayIndex(captureDates: [])
        Task { await refresh() }
    }

    func create(_ value: String) async throws {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        _ = try await coordinator.album(named: name)
        select(name)
    }
    func requestAccess() async {
        authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        await refresh()
    }

    func refresh() async {
        generation += 1
        let request = generation
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if readable && !observing {
            PHPhotoLibrary.shared().register(self)
            observing = true
        }
        let calendar = Calendar.current
        let rows = readable ? await Self.fetch(name: name) : []
        guard request == generation else { return }
        var groups: [Date: [PHAsset]] = [:]
        for asset in rows {
            guard let date = asset.creationDate else { continue }
            groups[calendar.startOfDay(for: date), default: []].append(asset)
        }
        byDay = groups
        history = DailyCaptureDayIndex(captureDates: Array(groups.keys), calendar: calendar)
        let status = status(on: Date())
        let captured: Bool? = status == .captured ? true : (authorization == .authorized ? false : nil)
        let previouslyCaptured = ReminderService.hasSelfieTaken(on: Date())
        if captured == true && !previouslyCaptured, let date = groups[calendar.startOfDay(for: Date())]?.first?.creationDate {
            await ReminderService.recordSelfieTaken(at: date)
        } else if captured == false && previouslyCaptured {
            UserDefaults.standard.removeObject(forKey: AppPreferenceKey.lastSelfieDate)
            await ReminderService.refreshRemindersFromStoredSettings()
        }
        guard request == generation else { return }
        if WidgetStatus(day: calendar.startOfDay(for: Date()), captured: captured).publish() {
            WidgetCenter.shared.reloadTimelines(ofKind: "ChameoToday")
        }
    }

    private nonisolated static func fetch(name: String) async -> [PHAsset] {
        guard let album = PhotoAlbumCoordinator.findAlbum(named: name) else { return [] }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "mediaType = %d", PHAssetMediaType.image.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(in: album, options: options)
        return result.objects(at: IndexSet(integersIn: 0..<result.count))
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { await refresh() }
    }

    func save(_ data: Data, date: Date) async throws {
        authorization = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if authorization == .notDetermined {
            authorization = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        }
        guard readable else { throw CocoaError(.userCancelled) }
        let album = try await coordinator.album(named: name)
        let place = UserDefaults.standard.bool(forKey: AppPreferenceKey.saveLocation) ? await location.requestCurrentLocation() : nil
        let id = try await PhotoAlbumCoordinator.insert(data, into: album, location: place, date: date)
        if await LocalPhotoStore.shared.settings().isEnabled {
            let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
            let source = asset.map(LocalPhotoSnapshot.init(asset:)) ?? LocalPhotoSnapshot(identifier: id, createdAt: date, modificationDate: nil)
            do { try await LocalPhotoStore.shared.saveOriginal(data, source: source) }
            catch { notice = L10n.string("Saved to Photos. The local copy could not be saved.") }
        }
        await ReminderService.recordSelfieTaken(at: date)
        // The committed asset may appear in a later change notification.
        // Release the draft immediately, independently of readback.
        Task { await refresh() }
    }

    func status(on day: Date) -> DailyCaptureStatus {
        if readable, history.capturedDays.contains(history.calendar.startOfDay(for: day)) { return .captured }
        return history.status(for: day, isAvailable: authorization == .authorized)
    }
}

struct AssetImage: View {
    let asset: PHAsset
    var detail = false
    var networkAllowed = true
    @State private var image: UIImage?
    @State private var request = PHInvalidImageRequestID
    @State private var failed = false
    @State private var token = UUID()
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                (detail ? Color.clear : Color.secondary.opacity(0.12))
                if let image {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: detail ? .fit : .fill)
                } else if failed { Image(systemName: "photo.badge.exclamationmark") }
                else { ProgressView() }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipped()
            .task(id: ImageTarget(id: asset.localIdentifier, size: geometry.size)) {
                if geometry.size.width > 0, geometry.size.height > 0 { load(size: geometry.size) }
            }
            .onDisappear { cancel() }
        }
    }

    private struct ImageTarget: Equatable { let id: String; let size: CGSize }

    private func cancel() {
        token = UUID()
        PHImageManager.default().cancelImageRequest(request)
    }

    private func load(size: CGSize) {
        cancel()
        let current = token
        image = nil
        failed = false
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = networkAllowed
        let target = CGSize(width: max(1, size.width * scale), height: max(1, size.height * scale))
        request = PHImageManager.default().requestImage(for: asset, targetSize: target,
            contentMode: detail ? .aspectFit : .aspectFill, options: options) { result, info in
                let final = info?[PHImageResultIsDegradedKey] as? Bool != true
                Task { @MainActor in
                    guard current == token else { return }
                    if let result { image = result }
                    else if final { failed = true }
                }
            }
    }
}
