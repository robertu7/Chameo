import AVKit
import Photos
import SwiftUI

struct PhoneTimelapse: View {
    @ObservedObject var album: PhoneAlbum
    @State private var options = TimelapseExportOptions()
    @State private var progress: TimelapseProgress?
    @State private var operation: Task<Void, Never>?
    @State private var total = 0
    @State private var player: AVPlayer?
    @State private var result: URL?
    @State private var message: String?
    @State private var saving = false

    private var photos: [PHAsset] {
        TimelapseSelection.items(from: album.byDay.values.flatMap { $0 }, options: options, calendar: .current, date: { $0.creationDate })
    }
    private var periods: [Date] {
        let component: Calendar.Component = options.range == .month ? .month : .year
        return Set(album.byDay.keys.compactMap { Calendar.current.dateInterval(of: component, for: $0)?.start }).sorted(by: >)
    }
    private static var file: URL { URL.documentsDirectory.appending(path: "Chameo Timelapse.mp4") }

    var body: some View {
        Form {
            if let player, let result {
                Section {
                    VideoPlayer(player: player).aspectRatio(1, contentMode: .fit).listRowInsets(EdgeInsets())
                }
                Section {
                    ShareLink(item: result) { Label("Share or Save to Files", systemImage: "square.and.arrow.up") }
                    Button("Save Video to Photos", systemImage: "photo.badge.plus") {
                        saving = true
                        Task {
                            defer { saving = false }
                            do {
                                try await PHPhotoLibrary.shared().performChanges {
                                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: result)
                                }
                                message = L10n.string("Saved to Photos")
                            } catch { message = error.localizedDescription }
                        }
                    }.disabled(saving)
                    Button("New Timelapse") { player.pause(); self.player = nil; self.result = nil }
                }
            } else {
                let selected = photos
                if !selected.isEmpty {
                    Section {
                        HStack(spacing: 4) {
                            ForEach(Array(Set([0, selected.count / 2, selected.count - 1])).sorted(), id: \.self) { index in
                                AssetImage(asset: selected[index], networkAllowed: false).aspectRatio(1, contentMode: .fit)
                            }
                        }.frame(maxWidth: .infinity, maxHeight: 160).clipShape(.rect(cornerRadius: 10)).padding(.vertical, 4)
                    }
                }
                Section {
                    Picker("Date range", selection: $options.range) {
                        ForEach(TimelapseDateRange.allCases) { Text($0.title).tag($0) }
                    }
                    if options.range != .allPhotos, !periods.isEmpty {
                        Picker(options.range.title, selection: $options.period) {
                            ForEach(periods, id: \.self) { date in
                                Text(options.range == .month ? date.formatted(.dateTime.month(.wide).year()) : date.formatted(.dateTime.year())).tag(date)
                            }
                        }
                    }
                    Picker("Photos per second", selection: $options.speed) {
                        ForEach(TimelapsePlaybackSpeed.allCases) { Text(String($0.rawValue)).tag($0) }
                    }
                }.disabled(operation != nil)
                Section {
                    LabeledContent("Photos", value: selected.count.formatted())
                    LabeledContent("Duration", value: Duration.seconds(Double(selected.count) / Double(options.speed.rawValue)).formatted(.units(allowed: [.seconds], fractionalPart: .show(length: 1))))
                }
                Section {
                    if let progress {
                        ProgressView(value: progressValue(progress), total: Double(max(total, 1)))
                        Text(progress.text(total: total)).font(.footnote).foregroundStyle(.secondary)
                        Button("Cancel", role: .cancel) { operation?.cancel() }
                    } else {
                        Button("Export Timelapse", systemImage: "film.stack") { export(selected) }.disabled(selected.isEmpty)
                        if FileManager.default.fileExists(atPath: Self.file.path) {
                            Button("Open Last Video", systemImage: "play.circle") { play() }
                        }
                    }
                }
            }
        }
        .navigationTitle(player == nil ? "Timelapse" : "Your Timelapse")
        .onChange(of: options.range) { if let date = periods.first { options.period = date } }
        .onDisappear { operation?.cancel(); player?.pause() }
        .phoneMessage($message)
    }

    private func play() {
        result = Self.file
        player = AVPlayer(url: Self.file)
    }

    private func progressValue(_ value: TimelapseProgress) -> Double {
        switch value {
        case .preparing: 0
        case .loadingPhoto(let index), .framesWritten(let index): Double(index)
        case .downloadingPhoto(let index, let fraction): Double(index) + fraction * 0.9
        case .saving: Double(total)
        }
    }

    private func export(_ selected: [PHAsset]) {
        guard operation == nil else { return }
        total = selected.count
        progress = .preparing
        let speed = options.speed
        operation = Task {
            defer { progress = nil; operation = nil }
            do {
                let summary = try await TimelapseService.generate(assets: selected.map(ChameoAsset.init), to: Self.file, speed: speed) { update in
                    await MainActor.run {
                        if let current = progress, update.order >= current.order { progress = update }
                    }
                }
                play()
                if summary.localCopyFailures > 0 { message = L10n.string("Video exported. Some local copies could not be saved.") }
            } catch is CancellationError {} catch { message = error.localizedDescription }
        }
    }
}
