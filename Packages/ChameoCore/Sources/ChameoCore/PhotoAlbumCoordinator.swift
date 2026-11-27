import CoreLocation
import Photos

public actor PhotoAlbumCoordinator {
    private let find: (String) -> PHAssetCollection?
    private let create: (String) async throws -> PHAssetCollection
    private var pending: [String: Task<PHAssetCollection, Error>] = [:]

    public init(find: @escaping (String) -> PHAssetCollection? = PhotoAlbumCoordinator.findAlbum,
         create: @escaping (String) async throws -> PHAssetCollection = PhotoAlbumCoordinator.createAlbum) {
        self.find = find
        self.create = create
    }

    public func album(named name: String) async throws -> PHAssetCollection {
        if let task = pending[name] { return try await task.value }
        if let existingAlbum = find(name) {
            return existingAlbum
        }

        let task = Task { try await create(name) }
        pending[name] = task
        defer { pending[name] = nil }
        return try await task.value
    }

    public static func findAlbum(named albumName: String) -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "title = %@", albumName)
        return PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: options).firstObject
    }

    public static func createAlbum(named name: String) async throws -> PHAssetCollection {
        var albumPlaceholder: PHObjectPlaceholder?
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(
                withTitle: name
            )
            albumPlaceholder = request.placeholderForCreatedAssetCollection
        }

        guard let localIdentifier = albumPlaceholder?.localIdentifier,
              let album = PHAssetCollection.fetchAssetCollections(
                withLocalIdentifiers: [localIdentifier],
                options: nil
              ).firstObject else {
            throw AlbumWriteError.albumUnavailable
        }

        return album
    }
}

public enum AlbumWriteError: Error {
    case albumUnavailable
    case insertionFailed
}

extension PhotoAlbumCoordinator {
    /// A successful transaction is the save boundary, even if a later fetch cannot see the asset.
    public static func insert(_ data: Data, into album: PHAssetCollection, location: CLLocation? = nil,
                              date: Date = Date()) async throws -> String {
        var identifier: String?
        try await PHPhotoLibrary.shared().performChanges {
            guard let albumChange = PHAssetCollectionChangeRequest(for: album) else { return }
            let creation = PHAssetCreationRequest.forAsset()
            creation.creationDate = date
            creation.location = location
            creation.addResource(with: .photo, data: data, options: nil)
            guard let asset = creation.placeholderForCreatedAsset else { return }
            albumChange.addAssets([asset] as NSArray)
            identifier = asset.localIdentifier
        }
        guard let identifier else { throw AlbumWriteError.insertionFailed }
        return identifier
    }
}
