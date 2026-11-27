import ChameoCore
import Photos
import SwiftUI
import UniformTypeIdentifiers

private struct DayPhoto: Identifiable {
    let asset: PHAsset
    var id: String { asset.localIdentifier }
}

struct LibraryView: View {
    @ObservedObject var album: PhoneAlbum
    @Binding var day: Date
    let openSettings: () -> Void
    let openCamera: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var month = Date()
    @State private var detail: DayPhoto?
    @State private var requesting = false
    @State private var showingTimelapse = false
    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = locale
        calendar.firstWeekday = 2
        return calendar
    }
    private var photos: [PHAsset] { album.byDay[calendar.startOfDay(for: day)] ?? [] }
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        NavigationStack {
            Group {
                if album.readable {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            if album.authorization == .limited {
                                Text("Only photos you have shared are visible.").font(.callout)
                                SettingsLink()
                            }
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 16) {
                                    monthTitle.fixedSize()
                                    Spacer(minLength: 0)
                                    monthControls
                                }
                                VStack(alignment: .leading, spacing: 8) {
                                    monthTitle
                                    monthControls
                                }
                            }
                            LazyVGrid(columns: columns, spacing: 4) {
                                ForEach(0..<7) { i in
                                    let index = (calendar.firstWeekday - 1 + i) % 7
                                    ViewThatFits(in: .horizontal) {
                                        Text(calendar.shortStandaloneWeekdaySymbols[index]).fixedSize()
                                        Text(calendar.veryShortStandaloneWeekdaySymbols[index])
                                    }
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel(calendar.standaloneWeekdaySymbols[index])
                                }
                                ForEach(DailyCaptureHistory.calendarDates(inMonthContaining: month, calendar: calendar), id: \.self) { date in
                                    dayButton(date)
                                }
                            }
                            Divider()
                            Text(day, format: .dateTime.month(.wide).day()).font(.title2.bold())
                                .accessibilityIdentifier("SelectedDayHeading")
                            if photos.isEmpty {
                                if album.status(on: day) == .pendingToday {
                                    Text("status.today.pending").foregroundStyle(.secondary)
                                    Button("Take Chameo", systemImage: "camera", action: openCamera)
                                        .buttonStyle(.borderedProminent)
                                } else {
                                    Text(album.authorization == .limited ? "No visible photos for this day." : "No Chameos for this day.")
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                                    ForEach(photos, id: \.localIdentifier) { asset in
                                        Button {
                                            detail = DayPhoto(asset: asset)
                                        } label: {
                                            AssetImage(asset: asset).aspectRatio(1, contentMode: .fit)
                                                .clipShape(.rect(cornerRadius: 12))
                                        }
                                        .accessibilityIdentifier("DayPhoto")
                                        .accessibilityLabel(asset.creationDate?.formatted() ?? String(localized: "Photo"))
                                    }
                                }
                            }
                        }.padding()
                    }
                } else {
                    ContentUnavailableView {
                        Label("Your Chameo album", systemImage: "photo.stack")
                    } description: {
                        Text("Allow Photos access to see your saved Chameos by day.")
                    } actions: {
                        if album.authorization == .notDetermined {
                            Button("Continue") {
                                requesting = true
                                Task { await album.requestAccess(); requesting = false }
                            }.disabled(requesting).buttonStyle(.borderedProminent)
                        } else { SettingsLink() }
                    }
                }
            }
            .navigationTitle("Library")
            .toolbar {
                if album.readable {
                    PhoneToolbarButton(title: "Timelapse", symbol: "film.stack", placement: .topBarLeading) {
                        showingTimelapse = true
                    }
                }
                PhoneToolbarButton(title: "Settings", symbol: "gearshape", action: openSettings)
            }
            .navigationDestination(isPresented: $showingTimelapse) { PhoneTimelapse(album: album) }
            .onChange(of: day, initial: true) { month = day }
            .fullScreenCover(item: $detail) { asset in
                PhotoDetail(photos: photos, initial: asset.asset)
            }
        }
    }

    private var monthTitle: some View {
        Text(month, format: .dateTime.month(.wide).year())
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private var monthControls: some View {
        HStack(spacing: 12) {
            Button {
                day = Date()
                month = day
            } label: {
                Text("Today")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(.tint)
            monthButton(-1)
            monthButton(1)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }

    private func monthButton(_ offset: Int) -> some View {
        let target = calendar.date(byAdding: .month, value: offset, to: month)
            .flatMap { calendar.dateInterval(of: .month, for: $0)?.start }
        return Button {
            guard let target else { return }
            day = target
            month = target
        } label: {
            Image(systemName: offset < 0 ? "chevron.backward" : "chevron.forward")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(target.map { $0 > Date() } ?? true)
        .accessibilityLabel(offset < 0 ? "Previous month" : "Next month")
    }

    private func dayButton(_ date: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: date)
        let status = album.status(on: date)
        return Button {
            day = date
        } label: {
            CalendarDayIndicator(date: date, status: status, isSelected: selected, diameter: 36)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
            .disabled(calendar.compare(date, to: Date(), toGranularity: .day) == .orderedDescending)
            .opacity(calendar.isDate(date, equalTo: month, toGranularity: .month) ? 1 : contrast == .increased ? 0.65 : 0.35)
            .accessibilityLabel(date.formatted(.dateTime.weekday(.wide).month(.wide).day().year().locale(locale)))
            .accessibilityValue(status.accessibleName)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private extension DailyCaptureStatus {
    var accessibleName: LocalizedStringKey {
        switch self {
        case .captured: "Captured"
        case .pendingToday: "Not captured yet"
        case .missed: "Missed"
        case .future: "Future"
        case .outsideTracking: "Before tracking began"
        case .unknown: "History unavailable"
        }
    }
}

private struct PhotoDetail: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [PHAsset]
    @State private var selection: String
    @State private var sharing: DayPhoto?
    @State private var deleting: DayPhoto?
    @State private var removeCopy = false
    @State private var hasCopy = false
    @State private var copiesEnabled = false
    @State private var resolvedPlace: (id: String, name: String)?
    @State private var controlsVisible = true
    @State private var busy = false
    @State private var message: String?

    init(photos: [PHAsset], initial: PHAsset) {
        self.photos = photos
        _selection = State(initialValue: initial.localIdentifier)
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(photos, id: \.localIdentifier) { asset in
                    AssetImage(asset: asset, detail: true)
                        .contentShape(Rectangle())
                        .onTapGesture { controlsVisible.toggle() }
                        .accessibilityLabel("Photo")
                        .accessibilityAction(named: controlsVisible ? Text("Hide controls") : Text("Show controls")) { controlsVisible.toggle() }
                        .tag(asset.localIdentifier)
                }
            }.tabViewStyle(.page(indexDisplayMode: .never))
                .safeAreaInset(edge: .bottom) {
                    if controlsVisible { filmstrip }
                }
                .background(.background)
                .toolbar(controlsVisible ? .visible : .hidden, for: .navigationBar)
                .navigationTitle(photos.first(where: { $0.localIdentifier == selection })?.creationDate?.formatted() ?? String(localized: "Photo"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                    if let asset = photos.first(where: { $0.localIdentifier == selection }) {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Share", systemImage: "square.and.arrow.up") { sharing = DayPhoto(asset: asset) }
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Menu {
                                if copiesEnabled {
                                    Button("Save Local Copy", systemImage: "folder.badge.plus") { saveCopy(asset) }
                                }
                                Button("Delete Photo", systemImage: "trash", role: .destructive) {
                                    removeCopy = false
                                    deleting = DayPhoto(asset: asset)
                                }
                            } label: { Label("Photo Actions", systemImage: "ellipsis.circle") }
                            .disabled(busy)
                        }
                    }
                }
                .task(id: selection) {
                    let selectedID = selection
                    copiesEnabled = await LocalPhotoStore.shared.settings().isEnabled
                    hasCopy = (try? await LocalPhotoStore.shared.hasSavedOriginal(for: selection)) == true
                    if let asset = photos.first(where: { $0.localIdentifier == selection }), let location = asset.location {
                        let name = await LocationNameService.name(for: location)
                        if !Task.isCancelled { resolvedPlace = (selectedID, name) }
                    }
                }
                .sheet(item: $deleting) { photo in
                    NavigationStack {
                        Form {
                            Text("Deleting this photo also removes it from devices using iCloud Photos.")
                            if hasCopy { Toggle("Also delete the local copy", isOn: $removeCopy) }
                            Button("Delete Photo", role: .destructive) { delete(photo.asset) }.disabled(busy)
                        }.navigationTitle("Delete Photo")
                        .toolbar { Button("Cancel") { deleting = nil }.disabled(busy) }
                    }.presentationDetents([.medium]).interactiveDismissDisabled(busy)
                }
                .phoneMessage($message)
                .sheet(item: $sharing) { PhotoShareSheet(asset: $0.asset) }
        }
    }

    private func saveCopy(_ asset: PHAsset) {
        busy = true
        Task {
            defer { busy = false }
            do {
                let original = try await PhotosTimelapsePhotoSource().original(for: asset.localIdentifier) { _ in }
                try await LocalPhotoStore.shared.saveOriginal(original.data, source: original.source, fileExtension: original.fileExtension,
                                                              representsCurrentOriginal: !original.source.hasAdjustments, restoreMissingCopy: true)
                hasCopy = true
                message = L10n.string("Local copy saved.")
            } catch { message = error.localizedDescription }
        }
    }

    private func delete(_ asset: PHAsset) {
        busy = true
        Task {
            defer { busy = false; deleting = nil }
            do {
                try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets([asset] as NSArray) }
                if removeCopy {
                    do { try await LocalPhotoStore.shared.trashOriginal(for: asset.localIdentifier) }
                    catch { message = error.localizedDescription; return }
                }
                dismiss()
            } catch { message = error.localizedDescription }
        }
    }

    @ViewBuilder private var filmstrip: some View {
        if let index = photos.firstIndex(where: { $0.localIdentifier == selection }) {
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    Text("\(index + 1) of \(photos.count)").monospacedDigit().fixedSize()
                    Spacer(minLength: 0)
                    if let location = photos[index].location, let url = GoogleMapsLink.url(for: location) {
                        Link(destination: url) {
                            Label {
                                if let place = resolvedPlace, place.id == selection {
                                    Text(place.name)
                                } else {
                                    Text("View on map")
                                }
                            } icon: { Image(systemName: "mappin.and.ellipse") }
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .lineLimit(1)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                ScrollViewReader { scroller in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 8) {
                            ForEach(photos, id: \.localIdentifier) { asset in
                                Button {
                                    selection = asset.localIdentifier
                                } label: {
                                    AssetImage(asset: asset).frame(width: 52, height: 52)
                                        .clipShape(.rect(cornerRadius: 8))
                                        .overlay {
                                            if selection == asset.localIdentifier {
                                                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
                                            }
                                        }
                                }
                                .accessibilityLabel(asset.creationDate?.formatted() ?? String(localized: "Photo"))
                                .accessibilityAddTraits(selection == asset.localIdentifier ? .isSelected : [])
                                .id(asset.localIdentifier)
                            }
                        }.padding(4)
                    }
                    .frame(height: 60)
                    .scrollIndicators(.hidden)
                    .onChange(of: selection, initial: true) { scroller.scrollTo(selection, anchor: .center) }
                }
            }.padding(.horizontal)
        }
    }
}

/// Let the share destination request the current photo at full resolution.
private struct PhotoShareSheet: UIViewControllerRepresentable {
    let asset: PHAsset

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.image.identifier, visibility: .all) { completion in
            let options = PHImageRequestOptions()
            options.version = .current
            options.isNetworkAccessAllowed = true
            options.deliveryMode = .highQualityFormat
            let progress = Progress(totalUnitCount: 100)
            options.progressHandler = { fraction, _, _, _ in
                progress.completedUnitCount = Int64(fraction * 100)
            }
            let manager = PHImageManager.default()
            let request = manager.requestImageDataAndOrientation(for: asset, options: options) { data, _, _, info in
                if let data {
                    progress.completedUnitCount = 100
                    completion(data, nil)
                } else {
                    completion(nil, info?[PHImageErrorKey] as? Error ?? CocoaError(.fileReadUnknown))
                }
            }
            progress.cancellationHandler = { manager.cancelImageRequest(request) }
            return progress
        }
        return UIActivityViewController(activityItemsConfiguration: UIActivityItemsConfiguration(itemProviders: [provider]))
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
