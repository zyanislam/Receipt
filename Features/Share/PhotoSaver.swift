import Foundation
import Photos

/// Adds pictures to your photos. Only asks to add, never to see what's there.
/// Photos calls back on a queue of its own, so this can't belong to a screen.
enum PhotoSaver {
    static func save(_ pictures: [Data]) async throws {
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else { throw ServiceError.photosDenied }
        try await PHPhotoLibrary.shared().performChanges {
            for picture in pictures { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: picture, options: nil) }
        }
    }
}
