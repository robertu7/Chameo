import AVFoundation
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import CoreImage
import Photos

enum TimelapseError: LocalizedError {
    case initializationFailed
    case noAssets
    case imageUnavailable
    case frameCreationFailed
    case writingFailed

    var errorDescription: String? {
        switch self {
        case .initializationFailed:
            return L10n.string("Could not start the timelapse export.")
        case .noAssets:
            return L10n.string("No Chameos are available for a timelapse.")
        case .imageUnavailable:
            return L10n.string("Could not load a photo for the timelapse.")
        case .frameCreationFailed:
            return L10n.string("Could not create a frame for the timelapse.")
        case .writingFailed:
            return L10n.string("Could not save the timelapse.")
        }
    }
}

enum TimelapseService {
    private static let videoSize = CGSize(width: 1080, height: 1080)
    typealias ProgressHandler = @Sendable (TimelapseProgress) async -> Void
    typealias ImageLoader = (PHAsset, @escaping @Sendable (Double) async -> Void) async throws -> CGImage
    private static let imageContext = CIContext(options: [.cacheIntermediates: false])

    struct GenerationSummary { let localCopyFailures: Int }

    @discardableResult
    static func generate(
        assets: [ChameoAsset], to outputURL: URL,
        speed: TimelapsePlaybackSpeed = .standard,
        onProgress: @escaping ProgressHandler = { _ in },
        imageLoader: ImageLoader? = nil,
        localPhotos: LocalPhotoStore = .shared,
        photoSource: any TimelapsePhotoSource = PhotosTimelapsePhotoSource()
    ) async throws -> GenerationSummary {
        guard !assets.isEmpty else {
            throw TimelapseError.noAssets
        }

        let localLoader = TimelapsePhotoLoader(store: localPhotos, source: photoSource)
        let loader: ImageLoader = imageLoader ?? { asset, download in
            try await localLoader.image(for: asset.localIdentifier, onDownload: download)
        }
        await onProgress(.preparing)
        try await generateFile(to: outputURL) { stagedURL in
            try await write(assets: assets, to: stagedURL, speed: speed, onProgress: onProgress, imageLoader: loader)
        }
        return GenerationSummary(localCopyFailures: await localLoader.failureCount)
    }

    /// The write closure must finish before the only cancellation/commit boundary.
    static func generateFile(
        to outputURL: URL, write: (URL) async throws -> Void
    ) async throws {
        try Task.checkCancellation()
        let fileManager = FileManager.default
        let replacementDirectory = try fileManager.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: outputURL,
            create: true
        )
        defer {
            try? fileManager.removeItem(at: replacementDirectory)
        }

        let stagedURL = replacementDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("mp4")
        try await write(stagedURL)
        try Task.checkCancellation()

        if fileManager.fileExists(atPath: outputURL.path) {
            _ = try fileManager.replaceItemAt(outputURL, withItemAt: stagedURL)
        } else {
            try fileManager.moveItem(at: stagedURL, to: outputURL)
        }
    }

    private static func write(
        assets: [ChameoAsset], to outputURL: URL, speed: TimelapsePlaybackSpeed, onProgress: @escaping ProgressHandler,
        imageLoader: @escaping ImageLoader
    ) async throws {
        let framesPerSecond: CMTimeScale = speed.rawValue
        let assetWriter: AVAssetWriter
        do {
            assetWriter = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        } catch {
            throw TimelapseError.initializationFailed
        }

        let outputSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoCompressionPropertiesKey: [AVVideoExpectedSourceFrameRateKey: Int(framesPerSecond)],
            AVVideoWidthKey: Int(videoSize.width),
            AVVideoHeightKey: Int(videoSize.height)
        ]
        guard assetWriter.canApply(outputSettings: outputSettings, forMediaType: .video) else {
            throw TimelapseError.initializationFailed
        }

        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: outputSettings)
        writerInput.expectsMediaDataInRealTime = false
        writerInput.mediaTimeScale = framesPerSecond

        let pixelBufferAttributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: Int(videoSize.width),
            kCVPixelBufferHeightKey as String: Int(videoSize.height),
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ]
        let pixelBufferAdaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: writerInput,
            sourcePixelBufferAttributes: pixelBufferAttributes
        )

        guard assetWriter.canAdd(writerInput) else {
            throw TimelapseError.initializationFailed
        }
        assetWriter.add(writerInput)

        guard assetWriter.startWriting() else {
            throw TimelapseError.writingFailed
        }
        assetWriter.startSession(atSourceTime: .zero)

        do {
            for (frameIndex, asset) in assets.enumerated() {
                try Task.checkCancellation()
                await onProgress(.loadingPhoto(frameIndex))
                let image = try await imageLoader(asset.asset) { fraction in
                    await onProgress(.downloadingPhoto(frameIndex, fraction))
                }
                try Task.checkCancellation()
                let pixelBuffer = try makePixelBuffer(
                    for: image,
                    using: pixelBufferAdaptor
                )

                try await waitUntilReady(writerInput, writer: assetWriter)
                let frameTime = CMTime(value: CMTimeValue(frameIndex), timescale: framesPerSecond)
                guard pixelBufferAdaptor.append(pixelBuffer, withPresentationTime: frameTime) else {
                    throw TimelapseError.writingFailed
                }
                await onProgress(.framesWritten(frameIndex + 1))
            }

            assetWriter.endSession(atSourceTime: CMTime(value: CMTimeValue(assets.count), timescale: framesPerSecond))
            writerInput.markAsFinished()
            await onProgress(.saving)
            let completion = TimelapseWriterCompletion()
            assetWriter.finishWriting { completion.finish() }
            try await waitForFinalization(isFinished: { completion.isFinished })

            try Task.checkCancellation()
            guard assetWriter.status == .completed else {
                throw TimelapseError.writingFailed
            }
        } catch {
            assetWriter.cancelWriting()
            try? FileManager.default.removeItem(at: outputURL)
            throw error
        }
    }

    private static func waitUntilReady(
        _ writerInput: AVAssetWriterInput,
        writer: AVAssetWriter
    ) async throws {
        try await waitForWriterReadiness(
            isReady: { writerInput.isReadyForMoreMediaData },
            isWriting: { writer.status == .writing }
        )
    }

    static func waitForWriterReadiness(isReady: () -> Bool, isWriting: () -> Bool) async throws {
        try Task.checkCancellation()
        while !isReady() {
            try Task.checkCancellation()
            guard isWriting() else {
                throw TimelapseError.writingFailed
            }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    static func image(
        for asset: PHAsset, onDownload: @escaping @Sendable (Double) async -> Void
    ) async throws -> CGImage {
        let imageManager = PHImageManager.default()
        let requestState = TimelapseImageRequestState()

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard requestState.install(continuation) else {
                    return
                }

                let options = PHImageRequestOptions()
                options.deliveryMode = .highQualityFormat
                options.version = .current
                options.resizeMode = .exact
                options.isNetworkAccessAllowed = true
                options.progressHandler = { fraction, _, _, _ in
                    guard fraction.isFinite, requestState.shouldReportProgress() else { return }
                    Task { await onDownload(fraction) }
                }

                let requestID = imageManager.requestImage(
                    for: asset,
                    targetSize: videoSize,
                    contentMode: .aspectFill,
                    options: options
                ) { image, info in
                    if let error = info?[PHImageErrorKey] as? Error {
                        requestState.resume(throwing: error)
                        return
                    }
                    if (info?[PHImageCancelledKey] as? Bool) == true {
                        requestState.resume(throwing: CancellationError())
                        return
                    }

                    guard (info?[PHImageResultIsDegradedKey] as? Bool) != true else { return }
                    guard let image else {
                        requestState.resume(throwing: TimelapseError.imageUnavailable)
                        return
                    }

#if os(iOS)
                    guard let ci = CIImage(image: image), let cgImage = imageContext.createCGImage(ci, from: ci.extent) else {
                        requestState.resume(throwing: TimelapseError.imageUnavailable)
                        return
                    }
#else
                    var proposedRect = CGRect(origin: .zero, size: image.size)
                    guard let cgImage = image.cgImage(
                        forProposedRect: &proposedRect,
                        context: nil,
                        hints: nil
                    ) else {
                        requestState.resume(throwing: TimelapseError.imageUnavailable)
                        return
                    }

#endif
                    requestState.resume(returning: cgImage)
                }
                requestState.setRequestID(requestID, imageManager: imageManager)
            }
        } onCancel: {
            requestState.cancel(imageManager: imageManager)
        }
    }

    static func waitForFinalization(isFinished: () -> Bool) async throws {
        while !isFinished() {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(20))
        }
        try Task.checkCancellation()
    }

    private static func makePixelBuffer(
        for image: CGImage,
        using adaptor: AVAssetWriterInputPixelBufferAdaptor
    ) throws -> CVPixelBuffer {
        guard let pool = adaptor.pixelBufferPool else {
            throw TimelapseError.frameCreationFailed
        }

        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &pixelBuffer)
        guard status == kCVReturnSuccess, let pixelBuffer else {
            throw TimelapseError.frameCreationFailed
        }

        let imageSize = CGSize(width: image.width, height: image.height)
        let scale = max(videoSize.width / imageSize.width, videoSize.height / imageSize.height)
        let scaledSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let cropOrigin = CGPoint(
            x: (scaledSize.width - videoSize.width) / 2,
            y: (scaledSize.height - videoSize.height) / 2
        )
        let renderedImage = CIImage(cgImage: image)
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .cropped(to: CGRect(origin: cropOrigin, size: videoSize))
            .transformed(by: CGAffineTransform(translationX: -cropOrigin.x, y: -cropOrigin.y))

        imageContext.render(
            renderedImage,
            to: pixelBuffer,
            bounds: CGRect(origin: .zero, size: videoSize),
            colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        )
        return pixelBuffer
    }
}
